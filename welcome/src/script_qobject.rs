//! `TestScript`: drives a window from a file for the screenshot tests
//! (`tools/screenshots.sh`). With TAMAGI_WELCOME_SCRIPT unset it is inert.
//!
//! One command per line, run by the window (`qml/ScriptRunner.qml`):
//!   act <name> [value]     an action, as a click would send it
//!   type <field> <text>    types into the field with that objectName
//!   click <name>           clicks the button or row with that objectName
//!   size <w> <h>           resizes the window
//!   shot <name>            saves the window as <TAMAGI_WELCOME_SHOTS>/<name>.png
//!   wait <ms>              lets background work (looking at a disk…) end
//!   state [key]            prints the window's state (or one key of it) as JSON
//!   quit                   closes the window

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
        #[qml_singleton]
        #[qproperty(bool, active)]
        #[qproperty(QString, shots_dir)]
        type TestScript = super::ScriptRust;

        /// The next command, or "" at the end.
        #[qinvokable]
        fn next_line(self: Pin<&mut TestScript>) -> QString;

        /// A line for the test log (stdout).
        #[qinvokable]
        fn log(self: &TestScript, line: &QString);
    }

    impl cxx_qt::Initialize for TestScript {}
}

use core::pin::Pin;
use cxx_qt::CxxQtType;
use cxx_qt_lib::QString;
use std::collections::VecDeque;

#[derive(Default)]
pub struct ScriptRust {
    active: bool,
    shots_dir: QString,
    lines: VecDeque<String>,
}

/// The commands of a script: blank lines and `#` comments left out.
pub fn parse(text: &str) -> VecDeque<String> {
    text.lines().map(str::trim).filter(|l| !l.is_empty() && !l.starts_with('#')).map(String::from).collect()
}

impl cxx_qt::Initialize for qobject::TestScript {
    fn initialize(mut self: Pin<&mut Self>) {
        let Some(path) = std::env::var_os("TAMAGI_WELCOME_SCRIPT") else { return };
        let text = std::fs::read_to_string(&path).unwrap_or_default();
        self.as_mut().rust_mut().lines = parse(&text);
        let dir = std::env::var("TAMAGI_WELCOME_SHOTS").unwrap_or_else(|_| ".".into());
        self.as_mut().set_shots_dir(QString::from(&dir));
        self.set_active(true);
    }
}

impl qobject::TestScript {
    pub fn next_line(self: Pin<&mut Self>) -> QString {
        let line = self.rust_mut().lines.pop_front().unwrap_or_default();
        QString::from(&line)
    }

    pub fn log(&self, line: &QString) {
        println!("{line}");
    }
}

#[cfg(test)]
mod tests {
    #[test]
    fn skips_comments_and_blanks() {
        let lines = super::parse("# walk\nact next\n\n  shot i02  \n");
        assert_eq!(lines, ["act next", "shot i02"]);
    }
}
