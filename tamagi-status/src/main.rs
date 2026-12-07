//! Tamagi Status — a read-only KDE window into the atomic system: who the
//! system is (os-release) and its bootc deployments (the one running, an
//! update waiting for the next boot, the one to go back to). It never runs
//! anything that changes the system.
//!
//! Same stack as tamagi-welcome: Rust + cxx-qt + Kirigami; the logic in
//! `status` (no toolkit, with tests), the window in `qml/Main.qml`.

// Shared with tamagi-welcome: the Tamagi TSV translations and the JSON writer.
#[allow(dead_code)]
#[path = "../../welcome/src/i18n.rs"]
mod i18n;
mod json;
#[allow(dead_code)]
#[path = "../../welcome/src/json.rs"]
mod jsonw;
mod status;
mod status_qobject;

use cxx_kde_frameworks::kconfigwidgets::kstylemanager::init_style;
use cxx_kde_frameworks::kcrash::KCrash;
use cxx_kde_frameworks::ki18n::{self, KLocalizedString};
use cxx_kde_frameworks::kiconthemes::KIconTheme;
use cxx_qt::casting::Upcast;
use cxx_qt_lib::{QByteArray, QGuiApplication, QQmlApplicationEngine, QQuickStyle, QString, QUrl};
use cxx_qt_lib_extras::QApplication;

fn main() -> std::process::ExitCode {
    if std::env::args().nth(1).as_deref() == Some("--version") {
        println!("tamagi-status-window {}", env!("CARGO_PKG_VERSION"));
        return std::process::ExitCode::SUCCESS;
    }
    // Inside the Flatpak the host's translations are under /run/host.
    if std::env::var_os("FLATPAK_ID").is_some() && std::env::var_os("TAMAGI_I18N_DIR").is_none() {
        std::env::set_var("TAMAGI_I18N_DIR", "/run/host/usr/share/tamagi/i18n");
    }
    KIconTheme::init_theme();
    let mut app = QApplication::new();
    init_style();
    KCrash::initialize();
    KLocalizedString::set_application_domain(&QByteArray::from("tamagi-status"));
    QGuiApplication::set_desktop_file_name(&QString::from("org.tamagi.Status"));
    if std::env::var_os("QT_QUICK_CONTROLS_STYLE").is_none() {
        QQuickStyle::set_style(&QString::from("org.kde.desktop"));
    }
    let mut engine = QQmlApplicationEngine::new();
    if let Some(mut engine) = engine.as_mut() {
        ki18n::setup_localized_context(engine.as_mut().upcast_pin());
        engine.load(&QUrl::from("qrc:/qt/qml/org/tamagi/status/qml/Main.qml"));
    }
    let code = match app.as_mut() {
        Some(app) => app.exec(),
        None => 1,
    };
    if code == 0 {
        std::process::ExitCode::SUCCESS
    } else {
        std::process::ExitCode::FAILURE
    }
}
