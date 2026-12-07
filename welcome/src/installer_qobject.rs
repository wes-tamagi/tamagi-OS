//! `InstallerBackend`, the QML side of `installer`: the window sends
//! `act(name, value)` and draws `state` (JSON). Looking at a disk and the
//! installation run on their own threads and come back on the Qt thread.

#[cxx_qt::bridge]
pub mod qobject {
    unsafe extern "C++" {
        include!("cxx-qt-lib/qstring.h");
        type QString = cxx_qt_lib::QString;
    }

    #[auto_cxx_name]
    unsafe extern "RustQt" {
        #[qobject]
        #[qml_element]
        #[qproperty(QString, state)]
        #[qproperty(QString, lang)]
        type InstallerBackend = super::InstallerRust;

        /// An action of the window (see `Installer::act`).
        #[qinvokable]
        fn act(self: Pin<&mut InstallerBackend>, name: &QString, value: &QString);

        /// The translation of an English text.
        #[qinvokable]
        fn t(self: &InstallerBackend, text: &QString) -> QString;

        /// The password fields must be emptied.
        #[qsignal]
        fn secrets_cleared(self: Pin<&mut InstallerBackend>);

        /// The window closes.
        #[qsignal]
        fn quit_requested(self: Pin<&mut InstallerBackend>);
    }

    impl cxx_qt::Threading for InstallerBackend {}
    impl cxx_qt::Initialize for InstallerBackend {}
}

use crate::installer::{remove_secret_files, Effect, Installer, Machine};
use crate::setup_system as sys;
use core::pin::Pin;
use cxx_qt::{CxxQtType, Threading};
use cxx_qt_lib::QString;

#[derive(Default)]
pub struct InstallerRust {
    state: QString,
    lang: QString,
    app: Option<Installer>,
}

impl cxx_qt::Initialize for qobject::InstallerBackend {
    fn initialize(mut self: Pin<&mut Self>) {
        sys::start_media_check(&sys::work_dir().join("verify"));
        remove_secret_files();
        let (app, effects) = Installer::new(Machine::detect());
        self.as_mut().rust_mut().app = Some(app);
        self.as_mut().run(effects);
        self.refresh();
    }
}

impl qobject::InstallerBackend {
    pub fn act(mut self: Pin<&mut Self>, name: &QString, value: &QString) {
        let effects = match self.as_mut().rust_mut().app.as_mut() {
            Some(app) => app.act(&name.to_string(), &value.to_string()),
            None => return,
        };
        self.as_mut().run(effects);
        self.refresh();
    }

    pub fn t(&self, text: &QString) -> QString {
        QString::from(&crate::i18n::tr(&text.to_string()))
    }

    /// Sends the state to the window again.
    fn refresh(mut self: Pin<&mut Self>) {
        let Some(app) = self.rust().app.as_ref() else { return };
        let state = QString::from(&app.state_json());
        let lang = QString::from(crate::i18n::lang());
        if self.lang() != &lang {
            self.as_mut().set_lang(lang);
        }
        self.as_mut().set_state(state);
    }

    fn run(mut self: Pin<&mut Self>, effects: Vec<Effect>) {
        for effect in effects {
            match effect {
                Effect::Detect { path, keyfile } => {
                    let qt = self.qt_thread();
                    std::thread::spawn(move || {
                        let (found, code) = sys::detect_home(&path, keyfile.as_deref());
                        let _ = qt.queue(move |mut o: Pin<&mut qobject::InstallerBackend>| {
                            if let Some(app) = o.as_mut().rust_mut().app.as_mut() {
                                app.detected(&path, found, code);
                            }
                            o.refresh();
                        });
                    });
                }
                Effect::Install { disk, answers, log } => {
                    let qt = self.qt_thread();
                    std::thread::spawn(move || {
                        sys::install(&disk, std::path::Path::new(&answers), std::path::Path::new(&log), move |event| {
                            let _ = qt.queue(move |mut o: Pin<&mut qobject::InstallerBackend>| {
                                let effects = match o.as_mut().rust_mut().app.as_mut() {
                                    Some(app) => app.event(event),
                                    None => return,
                                };
                                o.as_mut().run(effects);
                                o.refresh();
                            });
                        });
                    });
                }
                Effect::ClearSecrets => self.as_mut().secrets_cleared(),
                Effect::Quit => self.as_mut().quit_requested(),
                Effect::Reboot => sys::reboot(),
            }
        }
    }
}
