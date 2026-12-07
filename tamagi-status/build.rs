use cxx_qt_build::{CxxQtBuilder, QmlModule};

fn main() {
    CxxQtBuilder::new_qml_module(QmlModule::new("org.tamagi.status").qml_files(["qml/Main.qml"]))
        .files(["src/status_qobject.rs"])
        .build();
}
