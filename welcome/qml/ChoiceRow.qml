// A row of a choice list inside a FormCard: a check box or a radio button,
// the name, an optional description, and anything on the right (a badge, a
// size). The whole row is the control: a click anywhere, or Space, picks it.
// (FormCard's own delegates lay their `trailing` item out at zero width when
// the list is first made, so this row lays out its right side itself.)
import QtQuick
import QtQuick.Layouts
import QtQuick.Controls as QQC2
import org.kde.kirigami as Kirigami
import org.kde.kirigamiaddons.formcard as FormCard

FormCard.AbstractFormDelegate {
    id: row
    property bool radio: false
    property string description: ""
    // What goes on the right, laid out in a row.
    default property alias trailing: right.data
    checkable: true

    contentItem: RowLayout {
        spacing: Kirigami.Units.largeSpacing
        QQC2.CheckBox {
            visible: !row.radio
            checked: row.checked
            focusPolicy: Qt.NoFocus
            onClicked: row.click()
        }
        QQC2.RadioButton {
            visible: row.radio
            checked: row.checked
            focusPolicy: Qt.NoFocus
            onClicked: row.click()
        }
        ColumnLayout {
            Layout.fillWidth: true
            spacing: 0
            QQC2.Label {
                Layout.fillWidth: true
                text: row.text
                elide: Text.ElideRight
            }
            QQC2.Label {
                Layout.fillWidth: true
                visible: row.description !== ""
                text: row.description
                wrapMode: Text.Wrap
                color: Kirigami.Theme.disabledTextColor
            }
        }
        RowLayout {
            id: right
            spacing: Kirigami.Units.largeSpacing
        }
    }
}
