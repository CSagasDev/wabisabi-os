import QtQuick
import Wabi

// opacity of the Hub: the slider and its %. While it is dragged it shows where the finger is (the theme file is written
// a moment later); never below "minimum", so nothing can be made invisible by mistake.
Row {
    id: os
    property real value: 0
    property real minimum: 0.3
    signal movedTo(real v)
    property real dragging: -1
    readonly property real shown: dragging >= 0 ? dragging : value
    spacing: Theme.gapMedium
    Slider {
        width: Theme.sliderWidth; anchors.verticalCenter: parent.verticalCenter
        value: os.shown
        onMoved: v => { os.dragging = Math.max(os.minimum, Math.round(v * 100) / 100); os.movedTo(os.dragging); settle.restart() }
    }
    Label {
        width: Theme.valueWidth; anchors.verticalCenter: parent.verticalCenter
        horizontalAlignment: Text.AlignRight
        text: Math.round(os.shown * 100) + " %"
    }
    Timer { id: settle; interval: 600; onTriggered: os.dragging = -1 }
}
