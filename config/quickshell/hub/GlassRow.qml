import QtQuick
import QtQuick.Layouts
import Wabi

// a row of the transparency card: what it is, its opacity (slider and %) and, in its own column, the blur switch.
// The columns line up with the card's header ("opacity" · "blur").
RowLayout {
    id: r
    property string label: ""
    property bool strongLabel: false
    property real value: 0
    property real minimum: 0.3
    property bool blur: true
    property bool showBlur: true
    signal opacityMoved(real v)
    signal blurToggled()
    Layout.fillWidth: true
    Layout.minimumHeight: Theme.settingRowHeight
    spacing: Theme.gapLarge
    Label { text: r.label; strong: r.strongLabel; Layout.fillWidth: true; elide: Text.ElideRight }
    OpacitySlider { value: r.value; minimum: r.minimum; onMovedTo: v => r.opacityMoved(v) }
    Item {
        implicitWidth: Theme.blurColumn; implicitHeight: Theme.settingRowHeight
        Toggle { anchors.centerIn: parent; visible: r.showBlur; active: r.blur; onClicked: r.blurToggled() }
    }
}
