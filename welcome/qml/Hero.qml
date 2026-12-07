// The heading of a page: a large icon, the title and what the page is for.
import QtQuick
import QtQuick.Layouts
import QtQuick.Controls as QQC2
import org.kde.kirigami as Kirigami

RowLayout {
    id: hero
    property string icon: ""
    property string title: ""
    property string subtitle: ""
    spacing: Kirigami.Units.largeSpacing * 2

    Kirigami.Icon {
        source: hero.icon
        visible: hero.icon !== ""
        Layout.alignment: Qt.AlignTop
        implicitWidth: Kirigami.Units.iconSizes.huge
        implicitHeight: Kirigami.Units.iconSizes.huge
    }
    ColumnLayout {
        Layout.fillWidth: true
        spacing: Kirigami.Units.smallSpacing
        Kirigami.Heading {
            Layout.fillWidth: true
            text: hero.title
            level: 1
            wrapMode: Text.Wrap
        }
        QQC2.Label {
            Layout.fillWidth: true
            visible: hero.subtitle !== ""
            text: hero.subtitle
            wrapMode: Text.Wrap
            color: Kirigami.Theme.disabledTextColor
        }
    }
}
