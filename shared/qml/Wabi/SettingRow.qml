import QtQuick
import QtQuick.Layouts

// a row of a Hub card: what it is on the left (with an optional line under it), the control on the right.
RowLayout {
    id: row
    property string label: ""
    property string detail: ""
    property bool dimmed: false        // not available now (e.g. "soon")
    default property alias control: box.data
    Layout.fillWidth: true
    Layout.minimumHeight: Theme.settingRowHeight
    spacing: Theme.gapLarge
    ColumnLayout {
        Layout.fillWidth: true
        spacing: 0
        Label { text: row.label; opacity: row.dimmed ? Theme.alphaDisabled : 1; Layout.fillWidth: true; elide: Text.ElideRight }
        Note { visible: row.detail !== ""; text: row.detail; Layout.fillWidth: true; wrapMode: Text.WordWrap }
    }
    Row { id: box; spacing: Theme.gap; Layout.alignment: Qt.AlignVCenter | Qt.AlignRight }
}
