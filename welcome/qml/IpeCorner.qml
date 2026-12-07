// An ipê-amarelo branch in bloom in the bottom-right corner of a page: the
// Tamagi Ipê touch of the last page. Decoration only (no input, no focus).
import QtQuick
import org.kde.kirigami as Kirigami

Item {
    anchors.fill: parent
    Image {
        anchors.right: parent.right
        anchors.bottom: parent.bottom
        width: Math.min(parent.width * 0.42, Kirigami.Units.gridUnit * 22)
        height: width * 2 / 3
        source: "qrc:/tamagi/ipe-flowers.svg"
        sourceSize.width: width * 2
        fillMode: Image.PreserveAspectFit
        opacity: 0.85
        // The branch grows from the top-right corner: mirrored upside down it
        // rises from the bottom edge.
        mirrorVertically: true
    }
}
