import QtQuick

// level bar FOR READING ONLY (Claude usage, battery, volume and brightness indicator): round ends and
// no knob, so it does not look draggable. What is dragged is the Slider.
Item {
    id: p
    property real value: 0             // 0–1
    property int thickness: Theme.barThickness          // even
    property color tint: Theme.c.primary
    readonly property real v: Math.max(0, Math.min(1, value))
    implicitWidth: 120
    implicitHeight: thickness
    Rectangle {         // track
        anchors.verticalCenter: parent.verticalCenter
        width: parent.width; height: p.thickness; radius: p.thickness / 2 * Theme.round; color: Theme.track
    }
    Rectangle {         // level: never shorter than its height, so both ends stay round
        visible: p.v > 0
        anchors.verticalCenter: parent.verticalCenter
        width: Math.max(p.thickness, Math.round(p.width * p.v)); height: p.thickness; radius: p.thickness / 2 * Theme.round; color: p.tint
    }
}
