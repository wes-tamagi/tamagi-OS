//! tamagi-welcome — the first-login choices of TamagiOS and the installer of
//! the live media, as native KDE windows (Kirigami, through cxx-qt): a short
//! list of basics to tick and a browser, like the first boot of openSUSE
//! Aeon. Every item says how it is installed; the rest of the catalog is
//! `tamagi pkg`.
//!
//! The windows only collect the choices. Installing is done by the same back
//! ends the terminal assistant (`tamagi-firstrun`) uses: `tamagi pkg
//! --actions` and `tamagi-setup tpm-unlock on`; the live media installs with
//! `/usr/libexec/tamagi-install`.
//!
//! The logic lives in toolkit-free state machines (`firstrun`, `installer`)
//! with their own tests; the `*_qobject` modules hand them to QML (`qml/`).

mod askpass_qobject;
mod catalog;
mod cli;
mod firstrun;
mod firstrun_qobject;
mod flow;
mod i18n;
mod installer;
mod installer_qobject;
mod json;
mod method;
mod plan;
mod progress;
mod review;
mod script_qobject;
mod setup;
mod setup_system;
mod system;

use cxx_kde_frameworks::kconfigwidgets::kstylemanager::init_style;
use cxx_kde_frameworks::kcrash::KCrash;
use cxx_kde_frameworks::ki18n::{self, KLocalizedString};
use cxx_kde_frameworks::kiconthemes::KIconTheme;
use cxx_qt::casting::Upcast;
use cxx_qt_lib::{QByteArray, QGuiApplication, QQmlApplicationEngine, QQuickStyle, QString, QUrl};
use cxx_qt_lib_extras::QApplication;

/// Set for the installers this program starts; see `cli`.
pub const ASKPASS_ENV: &str = "TAMAGI_WELCOME_ASKPASS";

/// The real sudo, for when this program is called as `sudo` (see
/// `system::sudo_shim`).
pub const REAL_SUDO_ENV: &str = "TAMAGI_WELCOME_REAL_SUDO";

/// Opens one of the windows of `qml/` and runs it until it closes.
/// `desktop_id` names the .desktop file the window belongs to (its icon and
/// its place in the task bar).
fn run_window(qml: &str, desktop_id: &str) -> i32 {
    // Breeze icons and the KDE style also outside a Plasma session (the
    // installer runs under a bare KWin on the live media).
    KIconTheme::init_theme();
    let mut app = QApplication::new();
    init_style();
    KCrash::initialize();
    // Our own texts come from the Tamagi TSV catalogs (`i18n`); the KDE
    // components (Kirigami Addons) translate theirs through KI18n.
    KLocalizedString::set_application_domain(&QByteArray::from("tamagi-welcome"));
    QGuiApplication::set_desktop_file_name(&QString::from(desktop_id));
    if std::env::var_os("QT_QUICK_CONTROLS_STYLE").is_none() {
        QQuickStyle::set_style(&QString::from("org.kde.desktop"));
    }
    let mut engine = QQmlApplicationEngine::new();
    if let Some(mut engine) = engine.as_mut() {
        ki18n::setup_localized_context(engine.as_mut().upcast_pin());
        engine.load(&QUrl::from(&format!("qrc:/qt/qml/org/tamagi/welcome/qml/{qml}")));
    }
    match app.as_mut() {
        Some(app) => app.exec(),
        None => 1,
    }
}

fn main() -> std::process::ExitCode {
    use std::process::ExitCode;
    let mut argv = std::env::args();
    let program = argv.next().unwrap_or_default();
    let args: Vec<String> = argv.collect();
    // Called through the `sudo` link the installers find first in PATH:
    // hand over to the real sudo, asking for the password in the dialog.
    if std::path::Path::new(&program).file_name().is_some_and(|name| name == "sudo") {
        use std::os::unix::process::CommandExt;
        let real = std::env::var_os(REAL_SUDO_ENV).filter(|v| !v.is_empty()).unwrap_or_else(|| "/usr/bin/sudo".into());
        let error = std::process::Command::new(&real).args(cli::sudo_args(&args)).exec();
        eprintln!("tamagi-welcome: {}: {error}", real.to_string_lossy());
        return ExitCode::from(1);
    }
    let mode = match cli::parse(&args, std::env::var_os(ASKPASS_ENV).is_some()) {
        Ok(mode) => mode,
        Err(message) => {
            eprintln!("tamagi-welcome: {message}\n{}", cli::USAGE);
            return ExitCode::from(2);
        }
    };
    match mode {
        cli::Mode::Help => {
            println!("{}", cli::USAGE);
            ExitCode::SUCCESS
        }
        cli::Mode::Version => {
            println!("tamagi-welcome {}", env!("CARGO_PKG_VERSION"));
            ExitCode::SUCCESS
        }
        cli::Mode::Install => {
            let code = run_window("Installer.qml", "tamagi-installer");
            // Whatever way the window ended, no secret stays behind.
            installer::remove_secret_files();
            if code == 0 {
                ExitCode::SUCCESS
            } else {
                ExitCode::FAILURE
            }
        }
        cli::Mode::Askpass(prompt) => {
            if let Ok(mut p) = askpass_qobject::PROMPT.lock() {
                *p = prompt;
            }
            run_window("Askpass.qml", "org.tamagi.Welcome");
            match askpass_qobject::ANSWER.lock().ok().and_then(|mut a| a.take()) {
                Some(password) => {
                    println!("{password}");
                    ExitCode::SUCCESS
                }
                None => ExitCode::FAILURE,
            }
        }
        cli::Mode::Welcome { force } => {
            if !force && system::stamp_path().is_file() {
                return ExitCode::SUCCESS;
            }
            // The big part of the first Flatpak app is the shared runtime: it
            // starts downloading now, while the choices are made. If nothing
            // ends up using it, it is removed at the end.
            system::spawn_quiet(&["tamagi", "pkg", "prefetch"]);
            // The terminal apps start in step with the Plasma colour scheme.
            system::spawn_quiet(&["tamagi", "sys", "desktop", "theme", "sync"]);
            let code = run_window("Welcome.qml", "org.tamagi.Welcome");
            system::remove_sudo_shim();
            if code == 0 {
                ExitCode::SUCCESS
            } else {
                ExitCode::FAILURE
            }
        }
    }
}

/// `system_files/usr/share/tamagi` of the repository, for the tests that
/// check the real catalog and profiles (TAMAGI_TEST_SHARE overrides it).
#[cfg(test)]
pub(crate) fn test_share_dir() -> Option<std::path::PathBuf> {
    let dir = std::env::var_os("TAMAGI_TEST_SHARE")
        .map(std::path::PathBuf::from)
        .unwrap_or_else(|| std::path::PathBuf::from(concat!(env!("CARGO_MANIFEST_DIR"), "/../system_files/usr/share/tamagi")));
    dir.join("catalog.tsv").is_file().then_some(dir)
}
