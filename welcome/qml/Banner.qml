// The Ipê banner of the first page: the seigaiha waves of the Tamagi artwork
// (a crop of the "makoto" wallpaper) under the Ipê green, an ipê-amarelo
// branch in bloom on the right, the Tamagi logo and the title. It is dark in
// both themes, like the artwork it comes from.
import QtQuick
import QtQuick.Layouts
import QtQuick.Controls as QQC2
import org.kde.kirigami as Kirigami

Rectangle {
    id: banner
    property string title: ""
    property string subtitle: ""
    implicitHeight: Math.max(Kirigami.Units.gridUnit * 8, text.implicitHeight + Kirigami.Units.gridUnit * 2)
    radius: Kirigami.Units.cornerRadius
    color: "#16211c"
    clip: true

    Image {
        anchors.fill: parent
        source: "qrc:/tamagi/banner-makoto.jpg"
        fillMode: Image.PreserveAspectCrop
        horizontalAlignment: Image.AlignLeft
        asynchronous: false
    }
    // The Ipê green over the waves: solid behind the text, lighter on the right.
    Rectangle {
        anchors.fill: parent
        gradient: Gradient {
            orientation: Gradient.Horizontal
            GradientStop { position: 0.0; color: "#f216211c" }
            GradientStop { position: 0.55; color: "#cc16211c" }
            GradientStop { position: 1.0; color: "#5916211c" }
        }
    }
    Image {
        anchors.right: parent.right
        anchors.top: parent.top
        height: parent.height * 1.1
        width: height * 1.5
        source: "qrc:/tamagi/ipe-flowers.svg"
        sourceSize.height: height * 2
        fillMode: Image.PreserveAspectFit
        horizontalAlignment: Image.AlignRight
        verticalAlignment: Image.AlignTop
    }
    RowLayout {
        id: text
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.verticalCenter: parent.verticalCenter
        anchors.leftMargin: Kirigami.Units.gridUnit * 1.5
        anchors.rightMargin: parent.width * 0.3
        spacing: Kirigami.Units.largeSpacing * 2
        Kirigami.Icon {
            source: "tamagi-menu"
            implicitWidth: Kirigami.Units.iconSizes.huge
            implicitHeight: Kirigami.Units.iconSizes.huge
            Layout.alignment: Qt.AlignVCenter
        }
        ColumnLayout {
            Layout.fillWidth: true
            spacing: Kirigami.Units.smallSpacing
            Kirigami.Heading {
                Layout.fillWidth: true
                level: 1
                text: banner.title
                color: "#f2e9d0"
                wrapMode: Text.Wrap
            }
            // A short stroke of ipê gold under the title.
            Rectangle {
                implicitWidth: Kirigami.Units.gridUnit * 3
                implicitHeight: 3
                radius: 1.5
                color: "#d99d2b"
            }
            QQC2.Label {
                Layout.fillWidth: true
                visible: banner.subtitle !== ""
                text: banner.subtitle
                color: "#d8d3c0"
                wrapMode: Text.Wrap
            }
        }
    }
}
