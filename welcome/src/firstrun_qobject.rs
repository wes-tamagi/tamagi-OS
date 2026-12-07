//! `WelcomeBackend`, the QML side of `firstrun`: the window sends
//! `act(name, value)` and draws `state` (JSON). The installation runs on
//! its own thread and reports back on the Qt thread.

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
        type WelcomeBackend = super::WelcomeRust;

        /// An action of the window (see `FirstRun::act`).
        #[qinvokable]
        fn act(self: Pin<&mut WelcomeBackend>, name: &QString, value: &QString);

        /// The translation of an English text.
        #[qinvokable]
        fn t(self: &WelcomeBackend, text: &QString) -> QString;

        /// The window closes.
        #[qsignal]
        fn quit_requested(self: Pin<&mut WelcomeBackend>);
    }

    impl cxx_qt::Threading for WelcomeBackend {}
    impl cxx_qt::Initialize for WelcomeBackend {}
}

use crate::firstrun::{Effect, FirstRun, Offer};
use core::pin::Pin;
use cxx_qt::{CxxQtType, Threading};
use cxx_qt_lib::QString;

#[derive(Default)]
pub struct WelcomeRust {
    state: QString,
    lang: QString,
    app: Option<FirstRun>,
}

impl cxx_qt::Initialize for qobject::WelcomeBackend {
    fn initialize(mut self: Pin<&mut Self>) {
        self.as_mut().rust_mut().app = Some(FirstRun::new(Offer::detect()));
        self.refresh();
    }
}

impl qobject::WelcomeBackend {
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
                Effect::Install { steps, notification } => {
                    let qt = self.qt_thread();
                    std::thread::spawn(move || {
                        crate::system::run_plan(&steps, Some(notification), |event| {
                            let _ = qt.queue(move |mut o: Pin<&mut qobject::WelcomeBackend>| {
                                if let Some(app) = o.as_mut().rust_mut().app.as_mut() {
                                    app.event(event);
                                }
                                o.refresh();
                            });
                        });
                    });
                }
                Effect::Quit => self.as_mut().quit_requested(),
            }
        }
    }
}
