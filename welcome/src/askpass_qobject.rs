//! `AskpassBackend`: the password dialog `sudo` opens (through SUDO_ASKPASS)
//! when an installer needs the password and there is no terminal. The window
//! is `qml/Askpass.qml`; what was typed goes to stdout from `main`.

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
        #[qproperty(QString, prompt)]
        type AskpassBackend = super::AskpassRust;

        /// The password typed; the window closes after it.
        #[qinvokable]
        fn answer(self: &AskpassBackend, password: &QString);

        #[qinvokable]
        fn t(self: &AskpassBackend, text: &QString) -> QString;
    }

    impl cxx_qt::Initialize for AskpassBackend {}
}

use core::pin::Pin;
use cxx_qt_lib::QString;
use std::sync::Mutex;

/// The prompt sudo gave, set by `main` before the window opens.
pub static PROMPT: Mutex<String> = Mutex::new(String::new());
/// What the dialog ended with: the password, or nothing when cancelled.
pub static ANSWER: Mutex<Option<String>> = Mutex::new(None);

#[derive(Default)]
pub struct AskpassRust {
    prompt: QString,
}

impl cxx_qt::Initialize for qobject::AskpassBackend {
    fn initialize(self: Pin<&mut Self>) {
        let prompt = PROMPT.lock().map(|p| p.clone()).unwrap_or_default();
        self.set_prompt(QString::from(&prompt));
    }
}

impl qobject::AskpassBackend {
    pub fn answer(&self, password: &QString) {
        if let Ok(mut answer) = ANSWER.lock() {
            *answer = Some(password.to_string());
        }
    }

    pub fn t(&self, text: &QString) -> QString {
        QString::from(&crate::i18n::tr(&text.to_string()))
    }
}
