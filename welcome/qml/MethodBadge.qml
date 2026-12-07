// How an item is installed: "Flatpak", "Native" (with a lock: it asks for
// the password), "Box", "Container", "In your user". Tinted with the colour
// scheme's own roles, so it follows light, dark and the accent.
import QtQuick
import QtQuick.Layouts
import QtQuick.Controls as QQC2
import org.kde.kirigami as Kirigami

Rectangle {
    id: badge
    property var method: ({ kind: "flatpak", label: "", lock: false })
    readonly property color tint: method.kind === "flatpak" ? Kirigami.Theme.highlightColor
        : method.kind === "native" ? Kirigami.Theme.neutralTextColor
        : method.kind === "user" ? Kirigami.Theme.positiveTextColor
        : Kirigami.Theme.textColor
    implicitWidth: row.implicitWidth + Kirigami.Units.largeSpacing * 2
    implicitHeight: row.implicitHeight + Kirigami.Units.smallSpacing * 2
    radius: height / 2
    color: Qt.rgba(tint.r, tint.g, tint.b, 0.14)
    border.width: 1
    border.color: Qt.rgba(tint.r, tint.g, tint.b, 0.55)

    RowLayout {
        id: row
        anchors.centerIn: parent
        spacing: Kirigami.Units.smallSpacing
        Kirigami.Icon {
            visible: badge.method.lock === true
            source: "system-lock-screen-symbolic"
            implicitWidth: Kirigami.Units.iconSizes.small
            implicitHeight: Kirigami.Units.iconSizes.small
        }
        QQC2.Label {
            text: badge.method.label
            font: Kirigami.Theme.smallFont
        }
    }
}
