// Where the person is: "Step 2/5 · Account and region" over a row of
// segments, one per step (the current one and those before it filled).
import QtQuick
import QtQuick.Layouts
import QtQuick.Controls as QQC2
import org.kde.kirigami as Kirigami

ColumnLayout {
    id: header
    property int step: 1
    property int steps: 1
    property string label: ""
    property string stepWord: "Step"
    spacing: Kirigami.Units.smallSpacing

    RowLayout {
        Layout.fillWidth: true
        spacing: Kirigami.Units.smallSpacing
        // The step in the accent colour (the ipê gold in the Ipê scheme).
        QQC2.Label {
            text: header.stepWord + " " + header.step + "/" + header.steps
            color: Kirigami.Theme.highlightColor
            font.weight: Font.Bold
        }
        QQC2.Label {
            Layout.fillWidth: true
            text: "· " + header.label
            color: Kirigami.Theme.disabledTextColor
            font.weight: Font.DemiBold
            elide: Text.ElideRight
        }
    }
    RowLayout {
        Layout.fillWidth: true
        spacing: Kirigami.Units.smallSpacing
        Repeater {
            model: header.steps
            Rectangle {
                required property int index
                Layout.fillWidth: true
                implicitHeight: 4
                radius: 2
                color: index < header.step ? Kirigami.Theme.highlightColor : Kirigami.ColorUtils.linearInterpolation(Kirigami.Theme.backgroundColor, Kirigami.Theme.textColor, 0.2)
            }
        }
    }
}
