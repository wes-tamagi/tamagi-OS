// Local AI in the Plasma panel: whether llama-server runs, which model is
// loaded, the performance profile and the AI autopilot. It reads
// `tamagi ai status --json` (labels already translated) every 15 s while
// visible; the only things it changes are what the person clicks: starting the
// server, the autopilot (asks for the password), opening the AI popup or chat.
import QtQuick
import QtQuick.Layouts
import org.kde.plasma.plasmoid
import org.kde.plasma.components as PlasmaComponents
import org.kde.plasma.extras as PlasmaExtras
import org.kde.plasma.plasma5support as P5Support
import org.kde.kirigami as Kirigami

PlasmoidItem {
    id: root

    readonly property string statusCommand: "/usr/libexec/tamagi/ai status --json"
    property var st: ({ active: false, labels: {} })
    readonly property var l: st.labels || {}

    function label(key, fallback) {
        return l[key] || fallback;
    }
    function run(command) {
        exec.connectSource(command);
    }
    function poll() {
        exec.connectSource(statusCommand);
    }

    Plasmoid.icon: "tamagi-agent"
    toolTipMainText: label("title", "Local AI")
    toolTipSubText: st.active ? (st.loaded || st.model || label("running", "running")) : label("stopped", "stopped")

    P5Support.DataSource {
        id: exec
        engine: "executable"
        connectedSources: []
        onNewData: (source, data) => {
            if (source === root.statusCommand && data["exit code"] === 0) {
                try {
                    root.st = JSON.parse(data.stdout);
                } catch (e) {}
            } else if (source !== root.statusCommand) {
                root.poll(); // after an action, show its effect
            }
            disconnectSource(source);
        }
    }

    Timer {
        interval: 15000
        running: true
        repeat: true
        triggeredOnStart: true
        onTriggered: root.poll()
    }

    compactRepresentation: MouseArea {
        onClicked: root.expanded = !root.expanded
        Kirigami.Icon {
            anchors.fill: parent
            source: "tamagi-agent"
            active: parent.containsMouse
        }
        // A dot: green while the server runs, grey when it is stopped.
        Rectangle {
            width: Math.round(parent.width / 3.2)
            height: width
            radius: width / 2
            anchors.right: parent.right
            anchors.bottom: parent.bottom
            color: root.st.active ? Kirigami.Theme.positiveTextColor : Kirigami.Theme.disabledTextColor
            border.width: 1
            border.color: Kirigami.Theme.backgroundColor
        }
    }

    fullRepresentation: PlasmaExtras.Representation {
        Layout.preferredWidth: Kirigami.Units.gridUnit * 18
        Layout.preferredHeight: content.implicitHeight + Kirigami.Units.gridUnit * 2
        header: PlasmaExtras.PlasmoidHeading {
            PlasmaExtras.Heading {
                level: 3
                text: root.label("title", "Local AI")
            }
        }
        ColumnLayout {
            id: content
            anchors.fill: parent
            anchors.margins: Kirigami.Units.largeSpacing
            spacing: Kirigami.Units.smallSpacing

            GridLayout {
                columns: 2
                columnSpacing: Kirigami.Units.largeSpacing
                Layout.fillWidth: true
                PlasmaComponents.Label {
                    text: root.label("server", "Server")
                    opacity: 0.7
                }
                PlasmaComponents.Label {
                    Layout.fillWidth: true
                    text: root.st.active ? root.label("running", "running") : root.label("stopped", "stopped")
                    color: root.st.active ? Kirigami.Theme.positiveTextColor : Kirigami.Theme.textColor
                }
                PlasmaComponents.Label {
                    text: root.label("model", "Model")
                    opacity: 0.7
                }
                PlasmaComponents.Label {
                    Layout.fillWidth: true
                    elide: Text.ElideRight
                    text: root.st.model || root.label("setup", "No model yet: tamagi ai setup")
                }
                PlasmaComponents.Label {
                    text: root.label("loaded", "Loaded now")
                    opacity: 0.7
                }
                PlasmaComponents.Label {
                    Layout.fillWidth: true
                    elide: Text.ElideRight
                    text: root.st.loaded || root.label("none", "none")
                }
                PlasmaComponents.Label {
                    text: root.label("profile", "Performance profile")
                    opacity: 0.7
                }
                PlasmaComponents.Label {
                    Layout.fillWidth: true
                    text: root.st.profile || ""
                }
            }

            PlasmaComponents.Switch {
                Layout.fillWidth: true
                text: root.label("autopilot", "AI autopilot")
                checked: root.st.autopilot === true
                // Changing it asks for the password (pkexec), as in the terminal.
                onToggled: root.run("/usr/libexec/tamagi/tamagi-perf autopilot " + (checked ? "on" : "off"))
            }

            RowLayout {
                Layout.fillWidth: true
                Layout.topMargin: Kirigami.Units.smallSpacing
                PlasmaComponents.Button {
                    visible: !root.st.active
                    icon.name: "media-playback-start"
                    text: root.label("start", "Start the server")
                    onClicked: root.run("systemctl --user start llama-server.service")
                }
                PlasmaComponents.Button {
                    icon.name: "tamagi-agent"
                    text: root.label("ask", "Ask the local AI")
                    onClicked: {
                        root.expanded = false;
                        root.run("/usr/libexec/tamagi/popup tamagi ai ask");
                    }
                }
                PlasmaComponents.Button {
                    visible: root.st.active
                    icon.name: "internet-chat"
                    text: root.label("chat", "Open the chat")
                    onClicked: {
                        root.expanded = false;
                        Qt.openUrlExternally(root.st.url);
                    }
                }
            }
        }
    }
}
