// The installer of the live media (tamagi-welcome --install), in five steps:
// Welcome (language, edition) → Account and region → Disk and encryption →
// Review → Installing/Done. Everything it shows comes from InstallerBackend
// (src/installer.rs) as JSON; every click goes back as act(name, value).
import QtQuick
import QtQuick.Layouts
import QtQuick.Controls as QQC2
import org.kde.kirigami as Kirigami
import org.kde.kirigami.delegates as KD
import org.kde.kirigamiaddons.formcard as FormCard
import org.tamagi.welcome

Kirigami.ApplicationWindow {
    id: win
    width: 920
    height: 700
    minimumWidth: 640
    minimumHeight: 480
    title: s.title

    readonly property var s: JSON.parse(backend.state)
    readonly property var pages: ["welcome", "region", "disk", "review", "installing", "done"]
    readonly property real cardWidth: Kirigami.Units.gridUnit * 60
    property bool showLog: false

    function tr(text) {
        backend.lang; // re-evaluated when the language changes
        return backend.t(text);
    }
    function act(name, value) {
        backend.act(name, value === undefined ? "" : String(value));
    }
    function inTextField() {
        const item = win.activeFocusItem;
        return item !== null && item.hasOwnProperty("echoMode");
    }

    InstallerBackend {
        id: backend
        onQuitRequested: Qt.quit()
        onSecretsCleared: {
            for (const field of [pass1, pass2, luks1, luks2, pin1, pin2, oldLuks])
                field.text = "";
        }
    }
    ScriptRunner {
        window: win
    }

    Shortcut {
        sequences: ["Ctrl+Return", "Ctrl+Enter", "Alt+Right"]
        onActivated: win.act("next")
    }
    Shortcut {
        sequences: ["Return", "Enter"]
        enabled: !win.inTextField()
        onActivated: win.act("next")
    }
    Shortcut {
        sequences: ["Escape", "Alt+Left"]
        onActivated: win.act("back")
    }

    pageStack.globalToolBar.style: Kirigami.ApplicationHeaderStyle.None
    pageStack.initialPage: Kirigami.Page {
        id: page
        padding: Kirigami.Units.gridUnit
        topPadding: Kirigami.Units.largeSpacing

        header: Item {
            implicitHeight: steps.implicitHeight + Kirigami.Units.gridUnit
            StepHeader {
                id: steps
                anchors.fill: parent
                anchors.margins: Kirigami.Units.gridUnit
                anchors.bottomMargin: 0
                step: win.s.step
                steps: win.s.steps
                label: win.s.stepLabel
                stepWord: win.tr("Step")
            }
        }

        footer: QQC2.ToolBar {
            visible: win.s.page !== "installing"
            padding: Kirigami.Units.largeSpacing
            position: QQC2.ToolBar.Footer
            contentItem: RowLayout {
                spacing: Kirigami.Units.smallSpacing
                QQC2.Button {
                    visible: ["region", "disk", "review"].includes(win.s.page)
                    text: win.tr("Back")
                    icon.name: "go-previous"
                    onClicked: win.act("back")
                }
                Item {
                    Layout.fillWidth: true
                }
                QQC2.Button {
                    visible: win.s.page === "welcome"
                    text: win.tr("Just try it")
                    onClicked: win.act("close")
                }
                QQC2.Button {
                    visible: win.s.page === "done" && win.s.result === 0
                    text: win.tr("Stay in live mode")
                    onClicked: win.act("close")
                }
                QQC2.Button {
                    visible: win.s.page === "done" && win.s.result !== 0
                    text: win.tr("Close")
                    onClicked: win.act("close")
                }
                QQC2.Button {
                    visible: win.s.page !== "done" || win.s.result === 0
                    highlighted: true
                    text: win.s.page === "welcome" ? win.tr("Install now")
                        : win.s.page === "review" ? (win.s.review.keeping ? win.tr("Reinstall, keeping my files") : win.tr("Erase the disk and install"))
                        : win.s.page === "done" ? win.tr("Restart now")
                        : win.tr("Next")
                    icon.name: win.s.page === "review" && !win.s.review.keeping ? "edit-delete" : win.s.page === "done" ? "system-reboot" : "go-next"
                    onClicked: win.s.page === "done" ? win.act("reboot") : win.act("next")
                }
            }
        }

        ColumnLayout {
            anchors.fill: parent
            spacing: Kirigami.Units.largeSpacing

            StackLayout {
                Layout.fillWidth: true
                Layout.fillHeight: true
                currentIndex: win.pages.indexOf(win.s.page)

                // ── 1. Welcome: language and edition ───────────────────────
                QQC2.ScrollView {
                    contentWidth: availableWidth
                    ColumnLayout {
                        width: parent.width
                        spacing: Kirigami.Units.largeSpacing
                        Banner {
                            Layout.fillWidth: true
                            title: win.tr("Welcome to Tamagi")
                            subtitle: win.tr("This assistant installs Tamagi on this computer. Just a few questions: keyboard, time zone, your account and the disk.")
                        }
                        Kirigami.InlineMessage {
                            Layout.fillWidth: true
                            visible: win.s.secureBoot
                            type: Kirigami.MessageType.Warning
                            text: win.tr("Secure Boot is enabled in UEFI firmware. Turn Secure Boot off before installing: the installed system uses unsigned systemd-boot and will not start while Secure Boot is on.")
                        }
                        FormCard.FormHeader {
                            title: "Language · Idioma · Langue"
                            maximumWidth: win.cardWidth
                        }
                        FormCard.FormCard {
                            maximumWidth: win.cardWidth
                            Repeater {
                                model: win.s.langs
                                FormCard.FormRadioDelegate {
                                    required property string modelData
                                    required property int index
                                    objectName: "lang-" + index
                                    text: modelData
                                    checked: index === win.s.lang
                                    onClicked: win.act("lang", index)
                                }
                            }
                        }
                        FormCard.FormHeader {
                            title: win.tr("Edition")
                            maximumWidth: win.cardWidth
                        }
                        FormCard.FormCard {
                            maximumWidth: win.cardWidth
                            FormCard.FormRadioDelegate {
                                text: "Tamagi-DxAI"
                                description: win.tr("Workstation, local AI, OpenCode, containers, VMs and native Steam gaming.")
                                checked: win.s.edition === "dxai"
                                onClicked: win.act("edition", "dxai")
                            }
                            FormCard.FormRadioDelegate {
                                text: "SKL"
                                description: win.tr("School and institutional edition: student auto-login, locked panel, managed Chromium and teacher SSH.")
                                checked: win.s.edition === "skl"
                                onClicked: win.act("edition", "skl")
                            }
                        }
                        QQC2.Label {
                            Layout.fillWidth: true
                            wrapMode: Text.Wrap
                            color: Kirigami.Theme.disabledTextColor
                            text: win.tr("The disk only starts Tamagi at the very last step. If anything stops halfway, it is not left with a half-installed system.") + " " + win.tr("To only try the system, choose Just try it. The installer stays in the launcher: Install Tamagi.")
                        }
                    }
                }

                // ── 2. Account and region ──────────────────────────────────
                ColumnLayout {
                    spacing: Kirigami.Units.largeSpacing
                    QQC2.Label {
                        Layout.fillWidth: true
                        wrapMode: Text.Wrap
                        color: Kirigami.Theme.disabledTextColor
                        text: win.s.skl ? win.tr("Set the administrator password (teacher/IT) and the student auto-login account.") : win.tr("This will be the administrator account of the computer.")
                    }
                    RowLayout {
                        Layout.fillWidth: true
                        Layout.fillHeight: true
                        spacing: Kirigami.Units.gridUnit

                        // Keyboard and time zone.
                        ColumnLayout {
                            Layout.fillWidth: true
                            Layout.fillHeight: true
                            Layout.preferredWidth: 1
                            spacing: Kirigami.Units.largeSpacing
                            FormCard.FormCard {
                                maximumWidth: win.cardWidth
                                FormCard.FormComboBoxDelegate {
                                    objectName: "keyboard"
                                    text: win.tr("Keyboard")
                                    description: win.tr("Which keyboard does this computer have?")
                                    model: win.s.keyboards
                                    currentIndex: win.s.keyboard
                                    onActivated: index => win.act("keyboard", index)
                                }
                            }
                            RowLayout {
                                Layout.fillWidth: true
                                Kirigami.Heading {
                                    level: 4
                                    text: win.tr("Time zone")
                                }
                                QQC2.Label {
                                    Layout.fillWidth: true
                                    elide: Text.ElideRight
                                    color: Kirigami.Theme.disabledTextColor
                                    text: win.tr("Chosen") + ": " + win.s.zoneChosen
                                }
                            }
                            Kirigami.SearchField {
                                objectName: "zoneQuery"
                                Layout.fillWidth: true
                                placeholderText: win.tr("Search a city or zone")
                                onTextChanged: win.act("zoneQuery", text)
                            }
                            QQC2.Label {
                                visible: win.s.zones.length === 0
                                text: win.tr("Nothing found.")
                                color: Kirigami.Theme.disabledTextColor
                            }
                            QQC2.ScrollView {
                                Layout.fillWidth: true
                                Layout.fillHeight: true
                                ListView {
                                    id: zoneList
                                    clip: true
                                    model: win.s.zones
                                    delegate: KD.SubtitleDelegate {
                                        required property var modelData
                                        width: zoneList.width
                                        text: modelData.city
                                        subtitle: modelData.region
                                        highlighted: modelData.index === win.s.zone
                                        onClicked: win.act("zone", modelData.index)
                                    }
                                }
                            }
                        }

                        // The account.
                        QQC2.ScrollView {
                            Layout.fillWidth: true
                            Layout.fillHeight: true
                            Layout.preferredWidth: 1
                            contentWidth: availableWidth
                            ColumnLayout {
                                width: parent.width
                                spacing: 0
                                FormCard.FormHeader {
                                    title: win.tr("Your account")
                                    maximumWidth: win.cardWidth
                                }
                                FormCard.FormCard {
                                    maximumWidth: win.cardWidth
                                    FormCard.FormTextFieldDelegate {
                                        objectName: "fullname"
                                        label: win.tr("Full name")
                                        text: win.s.fullname
                                        onTextEdited: win.act("fullname", text)
                                    }
                                    FormCard.FormDelegateSeparator {}
                                    FormCard.FormTextFieldDelegate {
                                        objectName: "user"
                                        label: win.tr("Username")
                                        placeholderText: "usernumber1"
                                        text: win.s.user
                                        onTextEdited: win.act("user", text)
                                    }
                                    FormCard.FormDelegateSeparator {}
                                    FormCard.FormPasswordFieldDelegate {
                                        id: pass1
                                        objectName: "pass1"
                                        label: win.tr("Password")
                                        onTextEdited: win.act("pass1", text)
                                    }
                                    FormCard.FormDelegateSeparator {}
                                    FormCard.FormPasswordFieldDelegate {
                                        id: pass2
                                        objectName: "pass2"
                                        label: win.tr("Repeat the password")
                                        onTextEdited: win.act("pass2", text)
                                    }
                                    FormCard.FormDelegateSeparator {
                                        visible: win.s.skl
                                    }
                                    FormCard.FormTextFieldDelegate {
                                        objectName: "studentUser"
                                        visible: win.s.skl
                                        label: win.tr("Student auto-login account (no sudo)")
                                        text: win.s.studentUser
                                        onTextEdited: win.act("studentUser", text)
                                    }
                                    FormCard.FormDelegateSeparator {
                                        visible: win.s.skl
                                    }
                                    FormCard.FormTextFieldDelegate {
                                        objectName: "sklHomepage"
                                        visible: win.s.skl
                                        label: win.tr("School homepage URL (Chromium)")
                                        text: win.s.sklHomepage
                                        onTextEdited: win.act("sklHomepage", text)
                                    }
                                }
                            }
                        }
                    }
                }

                // ── 3. Disk and encryption ─────────────────────────────────
                ColumnLayout {
                    spacing: Kirigami.Units.largeSpacing
                    QQC2.Label {
                        Layout.fillWidth: true
                        wrapMode: Text.Wrap
                        color: Kirigami.Theme.disabledTextColor
                        text: win.tr("Choose the disk where Tamagi will be installed. Everything on it will be erased, unless you keep your files below.")
                    }
                    RowLayout {
                        Layout.fillWidth: true
                        Layout.fillHeight: true
                        spacing: Kirigami.Units.gridUnit

                        // The disk, and keeping the files on it.
                        QQC2.ScrollView {
                            Layout.fillWidth: true
                            Layout.fillHeight: true
                            Layout.preferredWidth: 1
                            contentWidth: availableWidth
                            ColumnLayout {
                                width: parent.width
                                spacing: Kirigami.Units.largeSpacing
                                FormCard.FormCard {
                                    maximumWidth: win.cardWidth
                                    FormCard.FormTextDelegate {
                                        visible: win.s.disks.length === 0
                                        text: win.tr("No disk found for the installation.")
                                    }
                                    Repeater {
                                        model: win.s.disks
                                        ChoiceRow {
                                            id: diskRow
                                            required property var modelData
                                            required property int index
                                            radio: true
                                            objectName: "disk-" + index
                                            text: modelData.name
                                            description: modelData.detail
                                            enabled: modelData.fits
                                            checked: index === win.s.disk
                                            onClicked: win.act("disk", index)
                                            QQC2.Label {
                                                text: diskRow.modelData.size
                                                color: Kirigami.Theme.disabledTextColor
                                            }
                                        }
                                    }
                                }
                                RowLayout {
                                    visible: win.s.detecting
                                    spacing: Kirigami.Units.smallSpacing
                                    QQC2.BusyIndicator {
                                        implicitWidth: Kirigami.Units.iconSizes.medium
                                        implicitHeight: Kirigami.Units.iconSizes.medium
                                        running: win.s.detecting
                                    }
                                    QQC2.Label {
                                        text: win.tr("Looking at the disk…")
                                    }
                                }
                                // An encrypted partition: its password, to look inside.
                                FormCard.FormCard {
                                    maximumWidth: win.cardWidth
                                    visible: !win.s.detecting && win.s.found.locked === true
                                    FormCard.FormTextDelegate {
                                        text: win.tr("This disk has an encrypted partition")
                                        description: win.s.found.selectedName + "\n" + win.tr("Type its current password to look for your files and keep them. Or go on: the disk is erased.")
                                    }
                                    FormCard.FormPasswordFieldDelegate {
                                        id: oldLuks
                                        objectName: "oldLuks"
                                        label: win.tr("Current disk password")
                                        onTextEdited: win.act("oldLuks", text)
                                        onAccepted: win.act("unlock")
                                    }
                                    FormCard.FormButtonDelegate {
                                        objectName: "unlock"
                                        text: win.tr("Unlock")
                                        icon.name: "unlock"
                                        onClicked: win.act("unlock")
                                    }
                                }
                                Kirigami.InlineMessage {
                                    Layout.fillWidth: true
                                    visible: win.s.unlockError && !win.s.detecting
                                    type: Kirigami.MessageType.Error
                                    text: win.tr("Incorrect password for the encrypted partition.")
                                }
                                FormCard.FormCard {
                                    maximumWidth: win.cardWidth
                                    visible: !win.s.detecting && win.s.found.preservable === true
                                    FormCard.FormSwitchDelegate {
                                        objectName: "keep"
                                        text: win.tr("Keep my files (/var/home) and reinstall only the system")
                                        description: win.s.found.keepDetail || ""
                                        checked: win.s.keep
                                        onToggled: win.act("keep", checked)
                                    }
                                }
                                // Other internal disks: where they are mounted.
                                ColumnLayout {
                                    visible: win.s.otherDisks.length > 0
                                    Layout.fillWidth: true
                                    spacing: 0
                                    FormCard.FormHeader {
                                        title: win.tr("Other disks detected")
                                        maximumWidth: win.cardWidth
                                    }
                                    FormCard.FormCard {
                                        maximumWidth: win.cardWidth
                                        FormCard.FormTextDelegate {
                                            text: win.tr("Secondary HDD/SSD")
                                            description: win.s.otherDisks.join(", ")
                                        }
                                        FormCard.FormRadioDelegate {
                                            text: win.tr("Keep in /run/media (on demand)")
                                            description: win.tr("Leave secondary disks untouched; mount them when clicked in Dolphin.")
                                            checked: win.s.extraDisks === "media"
                                            onClicked: win.act("extraDisks", "media")
                                        }
                                        FormCard.FormRadioDelegate {
                                            text: win.tr("Mount permanently in /mnt/…")
                                            description: win.tr("Add existing partitions to /etc/fstab (nofail, automount) under /mnt/<label-or-disk>. Their files are never erased.")
                                            checked: win.s.extraDisks === "mnt"
                                            onClicked: win.act("extraDisks", "mnt")
                                        }
                                    }
                                }
                            }
                        }

                        // How the disk is protected.
                        QQC2.ScrollView {
                            Layout.fillWidth: true
                            Layout.fillHeight: true
                            Layout.preferredWidth: 1
                            contentWidth: availableWidth
                            ColumnLayout {
                                width: parent.width
                                spacing: Kirigami.Units.largeSpacing
                                ColumnLayout {
                                    Layout.fillWidth: true
                                    spacing: Kirigami.Units.smallSpacing
                                    Kirigami.Heading {
                                        level: 4
                                        text: win.tr("Encryption")
                                    }
                                    QQC2.Label {
                                        Layout.fillWidth: true
                                        wrapMode: Text.Wrap
                                        color: Kirigami.Theme.disabledTextColor
                                        text: win.s.keepingLuks ? win.tr("This disk is already encrypted and keeps its current password.") : win.tr("With encryption, nobody can read your files if the computer is lost or stolen.")
                                    }
                                }
                                Kirigami.InlineMessage {
                                    Layout.fillWidth: true
                                    visible: win.s.keepingPlain
                                    type: Kirigami.MessageType.Information
                                    text: win.tr("The files kept on this disk are not encrypted. Encrypting needs erasing the disk.")
                                }
                                FormCard.FormCard {
                                    maximumWidth: win.cardWidth
                                    visible: !win.s.keepingLuks && !win.s.keepingPlain
                                    FormCard.FormSwitchDelegate {
                                        objectName: "encrypt"
                                        text: win.tr("Encrypt the disk (LUKS2)")
                                        checked: win.s.encrypt
                                        onToggled: win.act("encrypt", checked)
                                    }
                                    FormCard.FormPasswordFieldDelegate {
                                        id: luks1
                                        objectName: "luks1"
                                        visible: win.s.encrypt
                                        label: win.tr("Disk password (at least 8 characters)")
                                        onTextEdited: win.act("luks1", text)
                                    }
                                    FormCard.FormPasswordFieldDelegate {
                                        id: luks2
                                        objectName: "luks2"
                                        visible: win.s.encrypt
                                        label: win.tr("Repeat the password")
                                        onTextEdited: win.act("luks2", text)
                                    }
                                    FormCard.FormSectionText {
                                        visible: win.s.encrypt
                                        text: win.tr("Without the disk password there is no way to recover the files.")
                                    }
                                }
                                ColumnLayout {
                                    visible: win.s.encrypted && win.s.tpmPresent
                                    Layout.fillWidth: true
                                    spacing: 0
                                    FormCard.FormHeader {
                                        title: win.tr("Unlock at startup")
                                        maximumWidth: win.cardWidth
                                    }
                                    FormCard.FormCard {
                                        maximumWidth: win.cardWidth
                                        FormCard.FormRadioDelegate {
                                            objectName: "tpm-pin"
                                            text: win.tr("TPM chip + PIN (recommended)")
                                            description: win.tr("A short PIN at startup. Safe if the computer is stolen, and updates never lock the disk.")
                                            checked: win.s.tpm === "pin"
                                            onClicked: win.act("tpm", "pin")
                                        }
                                        FormCard.FormRadioDelegate {
                                            text: win.tr("TPM chip, automatic")
                                            description: win.tr("Opens by itself. Protects a disk taken out of the computer, not a stolen computer.")
                                            checked: win.s.tpm === "auto"
                                            onClicked: win.act("tpm", "auto")
                                        }
                                        FormCard.FormRadioDelegate {
                                            text: win.tr("Disk password only")
                                            description: win.tr("The long password at every startup.")
                                            checked: win.s.tpm === "off"
                                            onClicked: win.act("tpm", "off")
                                        }
                                    }
                                    FormCard.FormCard {
                                        maximumWidth: win.cardWidth
                                        Layout.topMargin: Kirigami.Units.largeSpacing
                                        visible: win.s.tpm === "pin"
                                        FormCard.FormPasswordFieldDelegate {
                                            id: pin1
                                            objectName: "pin1"
                                            label: win.tr("PIN (at least 6 characters)")
                                            onTextEdited: win.act("pin1", text)
                                        }
                                        FormCard.FormPasswordFieldDelegate {
                                            id: pin2
                                            objectName: "pin2"
                                            label: win.tr("Repeat the PIN")
                                            onTextEdited: win.act("pin2", text)
                                        }
                                        FormCard.FormSectionText {
                                            text: win.tr("The disk password stays as the recovery key.")
                                        }
                                    }
                                }
                            }
                        }
                    }
                }

                // ── 4. Review ──────────────────────────────────────────────
                QQC2.ScrollView {
                    contentWidth: availableWidth
                    ColumnLayout {
                        width: parent.width
                        spacing: Kirigami.Units.largeSpacing
                        Hero {
                            Layout.fillWidth: true
                            icon: "document-preview"
                            title: win.tr("Review")
                        }
                        // What cannot be undone is read before the summary.
                        Kirigami.InlineMessage {
                            Layout.fillWidth: true
                            visible: true
                            type: win.s.review.keeping ? Kirigami.MessageType.Information : Kirigami.MessageType.Error
                            text: win.s.review.warning
                        }
                        FormCard.FormCard {
                            maximumWidth: win.cardWidth
                            Repeater {
                                model: win.s.review.rows
                                FormCard.FormTextDelegate {
                                    required property var modelData
                                    text: modelData.label
                                    description: modelData.value
                                }
                            }
                        }
                    }
                }

                // ── 5. Installing ──────────────────────────────────────────
                ColumnLayout {
                    spacing: Kirigami.Units.gridUnit
                    Hero {
                        Layout.fillWidth: true
                        icon: "system-software-install"
                        title: win.tr("Installing Tamagi")
                        subtitle: win.tr("This takes a few minutes. Do not turn the computer off.")
                    }
                    RowLayout {
                        Layout.fillWidth: true
                        QQC2.Label {
                            Layout.fillWidth: true
                            elide: Text.ElideRight
                            text: win.s.stage
                        }
                        QQC2.Label {
                            text: win.s.progress + "%"
                            font.weight: Font.DemiBold
                        }
                    }
                    QQC2.ProgressBar {
                        Layout.fillWidth: true
                        from: 0
                        to: 100
                        value: win.s.progress
                    }
                    QQC2.Button {
                        Layout.alignment: Qt.AlignRight
                        flat: true
                        text: win.showLog ? win.tr("Hide details") : win.tr("Show details")
                        onClicked: win.showLog = !win.showLog
                    }
                    QQC2.ScrollView {
                        visible: win.showLog
                        Layout.fillWidth: true
                        Layout.fillHeight: true
                        QQC2.TextArea {
                            readOnly: true
                            font.family: "monospace"
                            text: win.s.log
                            wrapMode: TextEdit.Wrap
                            onTextChanged: cursorPosition = length
                        }
                    }
                    Item {
                        visible: !win.showLog
                        Layout.fillHeight: true
                    }
                }

                // ── Done ───────────────────────────────────────────────────
                Item {
                    // An ipê branch in bloom in the corner, behind the page.
                    IpeCorner {
                        visible: win.s.result === 0
                    }
                    ColumnLayout {
                        anchors.fill: parent
                        spacing: Kirigami.Units.gridUnit
                        Hero {
                            Layout.fillWidth: true
                            icon: win.s.result === 0 ? "dialog-ok" : "dialog-error"
                            title: win.s.result === 0 ? win.tr("Tamagi has been installed") : win.tr("The installation failed")
                            subtitle: win.s.result === 0 ? win.tr("Remove the installation media when the computer restarts.") : win.tr("The installation did not finish. You can try again from the launcher: Install Tamagi.")
                        }
                        QQC2.Label {
                            visible: win.s.result !== 0
                            Layout.fillWidth: true
                            wrapMode: Text.Wrap
                            text: win.tr("Log") + ": " + win.s.logPath
                        }
                        QQC2.ScrollView {
                            visible: win.s.result !== 0
                            Layout.fillWidth: true
                            Layout.fillHeight: true
                            QQC2.TextArea {
                                readOnly: true
                                font.family: "monospace"
                                text: win.s.logTail
                                wrapMode: TextEdit.Wrap
                            }
                        }
                        Item {
                            visible: win.s.result === 0
                            Layout.fillHeight: true
                        }
                    }
                }
            }

            Kirigami.InlineMessage {
                Layout.fillWidth: true
                visible: win.s.error !== null
                type: Kirigami.MessageType.Error
                text: win.s.error || ""
            }
        }
    }
}
