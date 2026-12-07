// The password dialog sudo opens through SUDO_ASKPASS (tamagi-welcome
// --askpass PROMPT): Enter gives the password, Esc or Cancel gives nothing.
import QtQuick
import QtQuick.Layouts
import QtQuick.Controls as QQC2
import org.kde.kirigami as Kirigami
import org.tamagi.welcome

Kirigami.ApplicationWindow {
    id: win
    width: 480
    height: 264
    minimumWidth: 400
    minimumHeight: 220
    title: backend.t("Password needed")

    function act(name, value) {
        if (name === "answer")
            win.answer();
        else if (name === "cancel")
            Qt.quit();
    }
    function answer() {
        backend.answer(password.text);
        Qt.quit();
    }

    AskpassBackend {
        id: backend
    }
    ScriptRunner {
        window: win
    }
    Shortcut {
        sequence: "Escape"
        onActivated: Qt.quit()
    }

    pageStack.globalToolBar.style: Kirigami.ApplicationHeaderStyle.None
    pageStack.initialPage: Kirigami.Page {
        padding: Kirigami.Units.gridUnit
        footer: QQC2.DialogButtonBox {
            padding: Kirigami.Units.largeSpacing
            QQC2.Button {
                text: backend.t("Cancel")
                QQC2.DialogButtonBox.buttonRole: QQC2.DialogButtonBox.RejectRole
            }
            QQC2.Button {
                text: backend.t("Continue")
                highlighted: true
                QQC2.DialogButtonBox.buttonRole: QQC2.DialogButtonBox.AcceptRole
            }
            onAccepted: win.answer()
            onRejected: Qt.quit()
        }
        ColumnLayout {
            anchors.fill: parent
            spacing: Kirigami.Units.largeSpacing
            RowLayout {
                spacing: Kirigami.Units.largeSpacing
                Kirigami.Icon {
                    source: "system-lock-screen-symbolic"
                    implicitWidth: Kirigami.Units.iconSizes.large
                    implicitHeight: Kirigami.Units.iconSizes.large
                }
                QQC2.Label {
                    Layout.fillWidth: true
                    wrapMode: Text.Wrap
                    text: backend.t("Installing native items changes the system: type your password to continue.")
                }
            }
            QQC2.Label {
                Layout.fillWidth: true
                elide: Text.ElideRight
                color: Kirigami.Theme.disabledTextColor
                text: backend.prompt
                visible: text !== ""
            }
            Kirigami.PasswordField {
                id: password
                objectName: "password"
                Layout.fillWidth: true
                placeholderText: backend.t("Password")
                focus: true
                onAccepted: win.answer()
            }
            Item {
                Layout.fillHeight: true
            }
        }
    }
}
