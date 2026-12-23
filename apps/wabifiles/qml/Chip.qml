import QtQuick
import QtQuick.Layouts
import Wabi

// a place or a disk on the top row: its icon on the left and its name, in one line, like the menu's keys. Active (where
// you are) = filled with the primary. "part" (0–1) draws a thin line at the bottom: how full a disk is (amber over 80 %,
// red over 90 %; -1 = none).
Item {
    id: c
    property string icon: ""
    property string text: ""
    property string detail: ""               // after the name, dimmer (a disk's space)
    property bool active: false
    property real part: -1
    signal clicked()
    readonly property bool hovered: area.containsMouse
    readonly property color ink: active ? Theme.c.on_primary : (hovered ? Theme.c.primary : Theme.c.text)
    implicitWidth: row.implicitWidth + Theme.controlMargin * 2
    implicitHeight: Theme.controlHeight

    Rectangle {
        anchors.fill: parent; radius: Theme.radiusControl
        color: c.active ? (c.hovered ? Theme.fillActiveHover : Theme.c.primary) : (c.hovered ? Theme.fillHover : Theme.fill)
        border.width: Theme.borderWidth
        border.color: c.active ? Theme.c.primary : Theme.line
        Behavior on color { ColorAnimation { duration: Theme.timeSwitch } }
    }
    RowLayout {
        id: row
        anchors.centerIn: parent
        spacing: Theme.gapMedium
        Label { text: c.icon; font.family: Theme.iconFont; font.pixelSize: Theme.iconSize; color: c.ink }
        Label { text: c.text; color: c.ink; strong: c.active }
        Label { visible: c.detail !== ""; text: c.detail; color: c.active ? Qt.alpha(Theme.c.on_primary, 0.75) : Theme.c.text_dim }
    }
    Rectangle {
        visible: c.part >= 0
        anchors { left: parent.left; bottom: parent.bottom; leftMargin: Theme.gapMedium; bottomMargin: Theme.gapSmall }
        height: 2; radius: 1
        width: (parent.width - Theme.gapMedium * 2) * Math.max(0, Math.min(1, c.part))
        color: c.active ? Theme.c.on_primary : c.part > 0.9 ? Theme.fixedRed : c.part > 0.8 ? Theme.amber : Theme.c.primary
        opacity: 0.85
    }
    Smile { visible: c.hovered; radius: Theme.radiusControl; tint: c.active ? Theme.c.on_primary : Theme.c.primary }
    MouseArea { id: area; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: c.clicked() }
}
