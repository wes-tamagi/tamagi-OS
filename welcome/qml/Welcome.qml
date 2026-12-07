// The first-login choices (tamagi-welcome): Welcome → Apps → GPU & drivers →
// Browser → (Encrypted disk) → Review → Installing → Done. Everything it
// shows comes from WelcomeBackend (src/firstrun.rs) as JSON; every click goes
// back as act(name, value).
import QtQuick
import QtQuick.Layouts
import QtQuick.Controls as QQC2
import org.kde.kirigami as Kirigami
import org.kde.kirigamiaddons.formcard as FormCard
import org.tamagi.welcome

Kirigami.ApplicationWindow {
    id: win
    width: 960
    height: 740
    minimumWidth: 640
    minimumHeight: 480
    title: tr("Welcome to Tamagi")

    readonly property var s: JSON.parse(backend.state)
    readonly property var pages: ["welcome", "apps", "drivers", "browser", "disk", "review", "installing", "done"]
    readonly property real cardWidth: Kirigami.Units.gridUnit * 60
    property bool showLog: false

    function tr(text) {
        backend.lang;
        return backend.t(text);
    }
    function act(name, value) {
        backend.act(name, value === undefined ? "" : String(value));
    }
    function inTextField() {
        const item = win.activeFocusItem;
        return item !== null && item.hasOwnProperty("echoMode");
    }

    WelcomeBackend {
        id: backend
        onQuitRequested: Qt.quit()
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

    // A catalog list: one card per category, a check row per item with how
    // it is installed and its size.
    component Sections: ColumnLayout {
        id: sections
        property var model: []
        spacing: 0
        Repeater {
            model: sections.model
            ColumnLayout {
                id: section
                required property var modelData
                Layout.fillWidth: true
                spacing: 0
                FormCard.FormHeader {
                    title: section.modelData.title
                    maximumWidth: win.cardWidth
                }
                FormCard.FormCard {
                    maximumWidth: win.cardWidth
                    Repeater {
                        model: section.modelData.items
                        ChoiceRow {
                            id: row
                            required property var modelData
                            objectName: "item-" + modelData.id
                            text: modelData.name
                            description: modelData.tagline || ""
                            checked: modelData.checked
                            onClicked: win.act("toggle", modelData.index)
                            MethodBadge {
                                method: row.modelData.method
                            }
                            QQC2.Label {
                                Layout.preferredWidth: Kirigami.Units.gridUnit * 4
                                horizontalAlignment: Text.AlignRight
                                color: Kirigami.Theme.disabledTextColor
                                text: row.modelData.size
                            }
                        }
                    }
                }
            }
        }
    }

    // A row with a name (and an optional detail) and a value on the right.
    component ValueRow: FormCard.AbstractFormDelegate {
        id: valueRow
        property string label: ""
        property string detail: ""
        property string value: ""
        property bool big: false
        background: null
        focusPolicy: Qt.NoFocus
        contentItem: RowLayout {
            spacing: Kirigami.Units.largeSpacing
            ColumnLayout {
                Layout.fillWidth: true
                spacing: 0
                QQC2.Label {
                    Layout.fillWidth: true
                    elide: Text.ElideRight
                    text: valueRow.label
                }
                QQC2.Label {
                    Layout.fillWidth: true
                    visible: valueRow.detail !== ""
                    wrapMode: Text.Wrap
                    color: Kirigami.Theme.disabledTextColor
                    text: valueRow.detail
                }
            }
            Kirigami.Heading {
                level: valueRow.big ? 3 : 5
                font.weight: valueRow.big ? Font.DemiBold : Font.Normal
                color: valueRow.big ? Kirigami.Theme.textColor : Kirigami.Theme.disabledTextColor
                text: valueRow.value
            }
        }
    }

    // One line explaining every badge.
    component Legend: Flow {
        spacing: Kirigami.Units.largeSpacing
        Repeater {
            model: win.s.legend
            RowLayout {
                required property var modelData
                spacing: Kirigami.Units.smallSpacing
                MethodBadge {
                    method: modelData
                }
                QQC2.Label {
                    text: modelData.short
                    font: Kirigami.Theme.smallFont
                    color: Kirigami.Theme.disabledTextColor
                }
            }
        }
    }

    pageStack.globalToolBar.style: Kirigami.ApplicationHeaderStyle.None
    pageStack.initialPage: Kirigami.Page {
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
                    visible: win.s.page === "welcome"
                    flat: true
                    text: win.tr("Skip for now")
                    onClicked: win.act("skip")
                }
                QQC2.Button {
                    visible: ["apps", "drivers", "browser", "disk", "review"].includes(win.s.page)
                    text: win.tr("Back")
                    icon.name: "go-previous"
                    onClicked: win.act("back")
                }
                Item {
                    Layout.fillWidth: true
                }
                QQC2.Button {
                    highlighted: true
                    text: win.s.page === "welcome" ? win.tr("Start")
                        : win.s.page === "review" ? win.s.review.finishLabel
                        : win.s.page === "done" ? win.tr("Close")
                        : win.tr("Next")
                    icon.name: win.s.page === "done" ? "dialog-ok" : win.s.page === "review" ? "run-install" : "go-next"
                    onClicked: win.act("next")
                }
            }
        }

        StackLayout {
            anchors.fill: parent
            currentIndex: win.pages.indexOf(win.s.page)

            // ── Welcome ────────────────────────────────────────────────────
            QQC2.ScrollView {
                contentWidth: availableWidth
                ColumnLayout {
                    width: parent.width
                    spacing: Kirigami.Units.largeSpacing
                    Banner {
                        Layout.fillWidth: true
                        title: win.tr("Welcome to Tamagi")
                        subtitle: win.tr("Atomic, lean system: the host is read-only and updates itself.") + " " + win.tr("Almost nothing comes installed: you choose what you want, now or later.")
                    }
                    FormCard.FormHeader {
                        title: win.tr("Every item says how it is installed")
                        maximumWidth: win.cardWidth
                    }
                    FormCard.FormCard {
                        maximumWidth: win.cardWidth
                        Repeater {
                            model: win.s.legend
                            FormCard.AbstractFormDelegate {
                                id: legendRow
                                required property var modelData
                                background: null
                                contentItem: RowLayout {
                                    spacing: Kirigami.Units.largeSpacing
                                    Item {
                                        Layout.preferredWidth: Kirigami.Units.gridUnit * 8
                                        implicitHeight: badge.implicitHeight
                                        MethodBadge {
                                            id: badge
                                            method: legendRow.modelData
                                        }
                                    }
                                    QQC2.Label {
                                        Layout.fillWidth: true
                                        wrapMode: Text.Wrap
                                        text: legendRow.modelData.explanation
                                    }
                                }
                            }
                        }
                    }
                    QQC2.Label {
                        Layout.fillWidth: true
                        wrapMode: Text.Wrap
                        color: Kirigami.Theme.disabledTextColor
                        text: win.tr("Tick the basics, GPU drivers, and a browser, then review. Nothing is installed before you confirm.")
                    }
                }
            }

            // ── Apps ───────────────────────────────────────────────────────
            ColumnLayout {
                spacing: Kirigami.Units.largeSpacing
                RowLayout {
                    Layout.fillWidth: true
                    Hero {
                        Layout.fillWidth: true
                        icon: "system-software-install"
                        title: win.tr("Apps to start with")
                        subtitle: win.tr("Tick what you want now (including LibreOffice, GE-Proton, or OpenCode). Everything else is one command away: tamagi pkg")
                    }
                    QQC2.Label {
                        Layout.alignment: Qt.AlignBottom
                        font.weight: Font.DemiBold
                        text: win.s.summary
                    }
                }
                Kirigami.SearchField {
                    objectName: "filter"
                    Layout.fillWidth: true
                    placeholderText: win.tr("Filter apps…")
                    onTextChanged: win.act("filter", text)
                }
                QQC2.ScrollView {
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    contentWidth: availableWidth
                    ColumnLayout {
                        width: parent.width
                        Kirigami.PlaceholderMessage {
                            Layout.fillWidth: true
                            visible: !win.s.basicsOffered || win.s.appsMatched === 0
                            text: !win.s.basicsOffered ? win.tr("Nothing to offer here. Later: tamagi pkg") : win.tr("No matching apps in this list. Search the full catalog anytime with: tamagi pkg")
                        }
                        Sections {
                            Layout.fillWidth: true
                            model: win.s.apps
                        }
                    }
                }
                Legend {
                    Layout.fillWidth: true
                }
            }

            // ── GPU & drivers ──────────────────────────────────────────────
            ColumnLayout {
                spacing: Kirigami.Units.largeSpacing
                RowLayout {
                    Layout.fillWidth: true
                    Hero {
                        Layout.fillWidth: true
                        icon: "video-display"
                        title: win.tr("GPU & hardware drivers")
                        subtitle: win.tr("Open-source AMD Radeon and Intel Mesa/Vulkan drivers ship built in. Select NVIDIA drivers, GPU compute stacks (CUDA / ROCm / oneAPI), or extra codecs if needed.")
                    }
                    QQC2.Label {
                        Layout.alignment: Qt.AlignBottom
                        font.weight: Font.DemiBold
                        text: win.s.summary
                    }
                }
                QQC2.ScrollView {
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    contentWidth: availableWidth
                    ColumnLayout {
                        width: parent.width
                        Kirigami.InlineMessage {
                            Layout.fillWidth: true
                            visible: true
                            type: Kirigami.MessageType.Information
                            text: win.s.gpuNotice
                        }
                        Kirigami.PlaceholderMessage {
                            Layout.fillWidth: true
                            visible: !win.s.driversOffered
                            text: win.tr("Nothing to offer here. Later: tamagi pkg")
                        }
                        Sections {
                            Layout.fillWidth: true
                            model: win.s.drivers
                        }
                    }
                }
                Legend {
                    Layout.fillWidth: true
                }
            }

            // ── Browser ────────────────────────────────────────────────────
            QQC2.ScrollView {
                contentWidth: availableWidth
                ColumnLayout {
                    width: parent.width
                    spacing: Kirigami.Units.largeSpacing
                    Hero {
                        Layout.fillWidth: true
                        icon: "internet-web-browser"
                        title: win.tr("Browser")
                        subtitle: win.tr("Chromium ships pre-installed with Google Account sign-in. Optionally install another browser, or keep Chromium.")
                    }
                    RowLayout {
                        Layout.fillWidth: true
                        spacing: Kirigami.Units.gridUnit
                        ColumnLayout {
                            Layout.fillWidth: true
                            Layout.preferredWidth: 1
                            Layout.alignment: Qt.AlignTop
                            spacing: 0
                            FormCard.FormHeader {
                                title: win.tr("Which browser?")
                                maximumWidth: win.cardWidth
                            }
                            FormCard.FormCard {
                                maximumWidth: win.cardWidth
                                Repeater {
                                    model: win.s.browsers
                                    ChoiceRow {
                                        id: browserRow
                                        required property var modelData
                                        required property int index
                                        radio: true
                                        objectName: "browser-" + index
                                        text: modelData.name
                                        checked: index === win.s.browser
                                        onClicked: win.act("browser", index)
                                        QQC2.Label {
                                            text: browserRow.modelData.size || ""
                                            color: Kirigami.Theme.disabledTextColor
                                        }
                                    }
                                }
                            }
                        }
                        ColumnLayout {
                            Layout.fillWidth: true
                            Layout.preferredWidth: 1
                            Layout.alignment: Qt.AlignTop
                            spacing: 0
                            QQC2.Label {
                                Layout.fillWidth: true
                                Layout.topMargin: Kirigami.Units.gridUnit
                                visible: win.s.browser === win.s.browserNone
                                wrapMode: Text.Wrap
                                color: Kirigami.Theme.disabledTextColor
                                text: win.tr("Keeping pre-installed Chromium. Install another browser anytime: tamagi browser install")
                            }
                            FormCard.FormHeader {
                                visible: win.s.browser !== win.s.browserNone
                                title: win.tr("Install how?")
                                maximumWidth: win.cardWidth
                            }
                            FormCard.FormCard {
                                visible: win.s.browser !== win.s.browserNone
                                maximumWidth: win.cardWidth
                                Repeater {
                                    model: win.s.browserMethods
                                    ChoiceRow {
                                        id: methodRow
                                        required property var modelData
                                        required property int index
                                        radio: true
                                        objectName: "browserMethod-" + index
                                        text: modelData.method.label
                                        description: modelData.text
                                        checked: index === win.s.browserMethod
                                        onClicked: win.act("browserMethod", index)
                                        MethodBadge {
                                            method: methodRow.modelData.method
                                        }
                                    }
                                }
                            }
                            QQC2.Label {
                                Layout.fillWidth: true
                                Layout.topMargin: Kirigami.Units.largeSpacing
                                visible: win.s.browser !== win.s.browserNone && win.s.browserMethods.length === 1
                                wrapMode: Text.Wrap
                                color: Kirigami.Theme.disabledTextColor
                                text: win.tr("This browser exists for Linux only as a Flatpak.")
                            }
                        }
                    }
                }
            }

            // ── Encrypted disk (only with a TPM not used yet) ──────────────
            ColumnLayout {
                spacing: Kirigami.Units.largeSpacing
                Hero {
                    Layout.fillWidth: true
                    icon: "security-high"
                    title: win.tr("Encrypted disk")
                }
                FormCard.FormCard {
                    maximumWidth: win.cardWidth
                    FormCard.FormSwitchDelegate {
                        objectName: "tpm"
                        text: win.tr("Unlock the disk with the TPM chip and a short PIN at boot, instead of the long password?")
                        checked: win.s.tpm
                        onToggled: win.act("tpm", checked)
                    }
                }
                QQC2.Label {
                    Layout.fillWidth: true
                    wrapMode: Text.Wrap
                    color: Kirigami.Theme.disabledTextColor
                    text: win.s.tpm ? win.tr("The password is asked for when this is set up.") : win.tr("Later: tamagi sys setup tpm-unlock pin")
                }
                Item {
                    Layout.fillHeight: true
                }
            }

            // ── Review ─────────────────────────────────────────────────────
            ColumnLayout {
                spacing: Kirigami.Units.largeSpacing
                Hero {
                    Layout.fillWidth: true
                    icon: "document-preview"
                    title: win.tr("Review")
                }
                Kirigami.PlaceholderMessage {
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    visible: win.s.review.empty
                    icon.name: "checkbox"
                    text: win.tr("Nothing selected: nothing will be installed.")
                    explanation: win.tr("Everything here is optional and stays available later in: tamagi pkg")
                }
                QQC2.ScrollView {
                    visible: !win.s.review.empty
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    contentWidth: availableWidth
                    ColumnLayout {
                        width: parent.width
                        spacing: Kirigami.Units.largeSpacing
                        Repeater {
                            model: win.s.review.groups
                            FormCard.FormCard {
                                id: group
                                required property var modelData
                                maximumWidth: win.cardWidth
                                FormCard.AbstractFormDelegate {
                                    background: null
                                    contentItem: RowLayout {
                                        spacing: Kirigami.Units.largeSpacing
                                        MethodBadge {
                                            method: group.modelData.method
                                        }
                                        QQC2.Label {
                                            Layout.fillWidth: true
                                            wrapMode: Text.Wrap
                                            color: Kirigami.Theme.disabledTextColor
                                            text: group.modelData.method.explanation
                                        }
                                    }
                                }
                                FormCard.FormDelegateSeparator {}
                                Repeater {
                                    model: group.modelData.items
                                    ValueRow {
                                        required property var modelData
                                        label: modelData.name
                                        value: modelData.size
                                    }
                                }
                            }
                        }
                        FormCard.FormCard {
                            visible: win.s.review.tpm
                            maximumWidth: win.cardWidth
                            FormCard.FormTextDelegate {
                                text: win.tr("Unlock the disk with the TPM chip and a PIN")
                                icon.name: "system-lock-screen-symbolic"
                            }
                        }
                    }
                }
                // The total and what asks for the password stay in view.
                FormCard.FormCard {
                    visible: !win.s.review.empty
                    maximumWidth: win.cardWidth
                    ValueRow {
                        label: win.tr("Approximate download")
                        detail: win.s.review.password || win.tr("Nothing here asks for the password.")
                        value: win.s.review.total
                        big: true
                    }
                }
            }

            // ── Installing ─────────────────────────────────────────────────
            ColumnLayout {
                spacing: Kirigami.Units.largeSpacing
                Hero {
                    Layout.fillWidth: true
                    icon: "system-software-install"
                    title: win.tr("Installing what you chose")
                    subtitle: win.tr("You can keep using the computer: this window tells you when it is done.")
                }
                RowLayout {
                    Layout.fillWidth: true
                    QQC2.ProgressBar {
                        Layout.fillWidth: true
                        from: 0
                        to: 1
                        value: win.s.progress
                    }
                    QQC2.Label {
                        Layout.preferredWidth: Kirigami.Units.gridUnit * 3
                        horizontalAlignment: Text.AlignRight
                        text: Math.round(win.s.progress * 100) + "%"
                    }
                }
                FormCard.FormCard {
                    maximumWidth: win.cardWidth
                    Repeater {
                        model: win.s.installSteps
                        FormCard.AbstractFormDelegate {
                            id: stepRow
                            required property var modelData
                            background: null
                            contentItem: RowLayout {
                                spacing: Kirigami.Units.largeSpacing
                                Item {
                                    implicitWidth: Kirigami.Units.iconSizes.smallMedium
                                    implicitHeight: Kirigami.Units.iconSizes.smallMedium
                                    QQC2.BusyIndicator {
                                        anchors.fill: parent
                                        visible: stepRow.modelData.state === "running"
                                        running: visible
                                    }
                                    Kirigami.Icon {
                                        anchors.fill: parent
                                        visible: stepRow.modelData.state === "done"
                                        source: "checkmark"
                                    }
                                }
                                ColumnLayout {
                                    Layout.fillWidth: true
                                    spacing: 0
                                    QQC2.Label {
                                        Layout.fillWidth: true
                                        text: stepRow.modelData.title
                                    }
                                    QQC2.Label {
                                        Layout.fillWidth: true
                                        visible: stepRow.modelData.stage !== ""
                                        elide: Text.ElideRight
                                        color: Kirigami.Theme.disabledTextColor
                                        font: Kirigami.Theme.smallFont
                                        text: stepRow.modelData.stage
                                    }
                                }
                            }
                        }
                    }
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

            // ── Done ───────────────────────────────────────────────────────
            Item {
                // An ipê branch in bloom in the corner, behind the page.
                IpeCorner {}
                QQC2.ScrollView {
                    anchors.fill: parent
                    contentWidth: availableWidth
                    ColumnLayout {
                        width: parent.width
                        spacing: Kirigami.Units.largeSpacing
                        Hero {
                            Layout.fillWidth: true
                            icon: win.s.problems ? "dialog-error" : "dialog-ok"
                            title: win.s.problems ? win.tr("Finished, but not everything was installed") : win.s.installed ? win.tr("Your apps are ready") : win.tr("Done")
                            subtitle: win.s.problems ? "" : win.s.installed ? win.tr("What you chose at first login has been installed.") : win.tr("Everything here is optional and stays available later in: tamagi pkg")
                        }
                        Kirigami.InlineMessage {
                            Layout.fillWidth: true
                            visible: win.s.problems
                            type: Kirigami.MessageType.Warning
                            text: win.s.failures.concat([win.tr("Try again with") + ": tamagi pkg"]).join("\n")
                        }
                        FormCard.FormHeader {
                            title: win.tr("Good to know")
                            maximumWidth: win.cardWidth
                        }
                        FormCard.FormCard {
                            maximumWidth: win.cardWidth
                            Repeater {
                                model: [
                                    "Super+Space opens the menu · Super+A the command palette · Super+K the shortcuts.",
                                    "Themes and wallpapers: System Settings (Colors & Themes, Wallpaper).",
                                    "More apps, by name: tamagi pkg (what the catalog does not list comes from Flathub).",
                                    "Ready-made sets (AI, development, games, office): tamagi sys profiles",
                                    "Every command of the system: tamagi"
                                ]
                                FormCard.FormTextDelegate {
                                    required property string modelData
                                    text: win.tr(modelData)
                                }
                            }
                        }
                        QQC2.Button {
                            Layout.alignment: Qt.AlignRight
                            visible: win.s.installed && win.s.log !== ""
                            flat: true
                            text: win.showLog ? win.tr("Hide details") : win.tr("Show details")
                            onClicked: win.showLog = !win.showLog
                        }
                        QQC2.TextArea {
                            Layout.fillWidth: true
                            visible: win.showLog && win.s.installed
                            readOnly: true
                            font.family: "monospace"
                            text: win.s.log
                            wrapMode: TextEdit.Wrap
                        }
                    }
                }
            }
        }
    }
}
