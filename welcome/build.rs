use cxx_qt_build::{CxxQtBuilder, QmlModule};

fn main() {
    CxxQtBuilder::new_qml_module(QmlModule::new("org.tamagi.welcome").qml_files([
        "qml/Installer.qml",
        "qml/Welcome.qml",
        "qml/Askpass.qml",
        "qml/StepHeader.qml",
        "qml/Hero.qml",
        "qml/Banner.qml",
        "qml/IpeCorner.qml",
        "qml/MethodBadge.qml",
        "qml/ChoiceRow.qml",
        "qml/ScriptRunner.qml",
    ]))
    .qrc("qml/assets/assets.qrc")
    .files(["src/installer_qobject.rs", "src/firstrun_qobject.rs", "src/askpass_qobject.rs", "src/script_qobject.rs"])
    .build();
}
