// Tamagi Status: who the system is and its bootc deployments — the one
// running, an update waiting for the next boot, the one to go back to.
// Read-only: nothing here changes the system.
import QtQuick
import QtQuick.Layouts
import QtQuick.Controls as QQC2
import org.kde.kirigami as Kirigami
import org.kde.kirigamiaddons.formcard as FormCard
import org.tamagi.status

Kirigami.ApplicationWindow {
    id: win
    width: 720
    height: 640
    minimumWidth: 480
    minimumHeight: 420
    title: tr("Tamagi Status")

    readonly property var s: JSON.parse(status.state)

    function tr(text) {
        return status.t(text);
    }

    SystemStatus {
        id: status
    }
    Timer {
        running: status.shotPath !== ""
        interval: 1200
        onTriggered: win.pageStack.grabToImage(result => {
            result.saveToFile(status.shotPath);
            Qt.quit();
        })
    }

    // A deployment: its version, when it was built, its digest and image.
    component DeploymentRow: FormCard.AbstractFormDelegate {
        id: row
        property string label: ""
        property var deployment: null
        property string empty: ""
        property string iconName: ""
        background: null
        focusPolicy: Qt.NoFocus
        contentItem: RowLayout {
            spacing: Kirigami.Units.largeSpacing
            Kirigami.Icon {
                source: row.iconName
                implicitWidth: Kirigami.Units.iconSizes.medium
                implicitHeight: Kirigami.Units.iconSizes.medium
                Layout.alignment: Qt.AlignTop
            }
            ColumnLayout {
                Layout.fillWidth: true
                spacing: 0
                QQC2.Label {
                    Layout.fillWidth: true
                    text: row.label
                    color: Kirigami.Theme.disabledTextColor
                    font: Kirigami.Theme.smallFont
                }
                Kirigami.Heading {
                    Layout.fillWidth: true
                    level: 4
                    text: row.deployment ? row.deployment.version : row.empty
                    color: row.deployment ? Kirigami.Theme.textColor : Kirigami.Theme.disabledTextColor
                }
                QQC2.Label {
                    Layout.fillWidth: true
                    visible: row.deployment !== null
                    wrapMode: Text.Wrap
                    color: Kirigami.Theme.disabledTextColor
                    text: row.deployment ? [row.deployment.time, row.deployment.digest, row.deployment.image].filter(x => x !== "").join(" · ") : ""
                }
                QQC2.Label {
                    Layout.fillWidth: true
                    visible: row.deployment !== null && row.deployment.downloadOnly === true
                    wrapMode: Text.Wrap
                    color: Kirigami.Theme.neutralTextColor
                    text: win.tr("Downloaded, but held back: it is not applied at the next boot.")
                }
            }
        }
    }

    component InfoRow: FormCard.AbstractFormDelegate {
        id: info
        property string label: ""
        property string value: ""
        visible: value !== ""
        background: null
        focusPolicy: Qt.NoFocus
        contentItem: RowLayout {
            spacing: Kirigami.Units.largeSpacing
            QQC2.Label {
                Layout.preferredWidth: Kirigami.Units.gridUnit * 8
                text: info.label
                color: Kirigami.Theme.disabledTextColor
            }
            QQC2.Label {
                Layout.fillWidth: true
                text: info.value
                wrapMode: Text.Wrap
            }
        }
    }

    pageStack.initialPage: Kirigami.ScrollablePage {
        title: win.tr("Tamagi Status")
        actions: [
            Kirigami.Action {
                objectName: "refresh"
                text: win.tr("Refresh")
                icon.name: "view-refresh"
                onTriggered: status.refresh()
            }
        ]

        ColumnLayout {
            spacing: 0

            FormCard.FormHeader {
                title: win.tr("System")
            }
            FormCard.FormCard {
                InfoRow {
                    label: win.tr("Name")
                    value: win.s.osName || ""
                }
                InfoRow {
                    label: win.tr("Version")
                    value: win.s.osVersion || ""
                }
                InfoRow {
                    label: win.tr("Edition")
                    value: win.s.osVariant || ""
                }
                InfoRow {
                    label: win.tr("Build")
                    value: win.s.osBuild || ""
                }
            }

            FormCard.FormHeader {
                title: win.tr("Deployments")
            }
            Kirigami.PlaceholderMessage {
                Layout.fillWidth: true
                Layout.margins: Kirigami.Units.gridUnit
                visible: win.s.error !== null && win.s.error !== undefined
                icon.name: "dialog-information"
                text: win.tr("No update status yet")
                explanation: win.s.error || ""
            }
            FormCard.FormCard {
                visible: !win.s.error
                DeploymentRow {
                    label: win.tr("Running now")
                    iconName: "emblem-success"
                    deployment: win.s.booted || null
                    empty: win.tr("unknown")
                }
                FormCard.FormDelegateSeparator {}
                DeploymentRow {
                    label: win.tr("At the next boot")
                    iconName: "system-software-update"
                    deployment: win.s.staged || null
                    empty: win.tr("No update waiting")
                }
                FormCard.FormDelegateSeparator {}
                DeploymentRow {
                    label: win.tr("To go back to (rollback)")
                    iconName: "edit-undo"
                    deployment: win.s.rollback || null
                    empty: win.tr("None")
                }
            }
            FormCard.FormSectionText {
                visible: !win.s.error
                text: [win.s.tracking ? win.tr("Updates come from") + " " + win.s.tracking : "", win.s.checked ? win.tr("Checked") + " " + win.s.checked : ""].filter(x => x !== "").join(" · ")
            }
            FormCard.FormSectionText {
                text: win.tr("Updates are applied at the next boot, as a whole. To go back to the previous version: tamagi update rollback")
            }
        }
    }
}
