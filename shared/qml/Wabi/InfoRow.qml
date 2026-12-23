import QtQuick
import QtQuick.Layouts

// row of an InfoBox: the name on the left, in the border tone and with a fixed width (Theme.labelWidth, 72) so the values
// line up in a column; the value on the right. If it carries something else instead of text (two-column speed, the
// wifi band), it goes as a child and "value" is left empty.
RowLayout {
    id: d
    property string label: ""
    property string value: ""
    property color tint: Theme.c.text
    Layout.fillWidth: true
    spacing: Theme.gapMedium
    Label { text: d.label; color: Theme.c.outline; Layout.preferredWidth: Theme.labelWidth }
    Label { visible: d.value !== ""; text: d.value; color: d.tint; elide: Text.ElideRight; Layout.fillWidth: true }
}
