import QtQuick
import Wabi

// one workspace in the bar, without a number (Theme.wsNumbers = false):
//   pill (primary) = where you are · ring = seen on another monitor · dot = has windows · dim dot = empty and not seen
// The box hugs the mark (a dot or ring in Theme.wsMarkBox, the pill in its own width, growing with a short animation)
// and the click also covers half the gap to each neighbor, so the marks sit close without being hard to hit.
// The mouse lights it up and puts the smile under it. Same properties as the numbered bubble, so the bar treats both alike.
Item {
    id: m
    required property int num
    property bool active: false      // here
    property bool ring: false        // seen on another monitor
    property bool dot: false         // has windows
    property bool dim: false         // empty and not seen
    signal clicked()
    implicitWidth: m.active ? Theme.wsPillWidth : Theme.wsMarkBox
    Behavior on implicitWidth { NumberAnimation { duration: Theme.timeSwitch; easing.type: Theme.easing } }
    implicitHeight: Theme.bubble

    Rectangle {
        anchors.centerIn: parent
        width: m.active ? Theme.wsPillWidth : (m.ring ? Theme.wsRingSize : Theme.wsDot)
        height: m.active ? Theme.wsPillHeight : (m.ring ? Theme.wsRingSize : Theme.wsDot)
        radius: height / 2 * Theme.round
        color: m.active ? (area.containsMouse ? Theme.fillActiveHover : Theme.c.primary)
             : m.ring ? "transparent"
             : area.containsMouse ? Theme.c.primary
             : m.dot ? Theme.c.text : Qt.alpha(Theme.c.text_dim, 0.45)
        border.width: m.ring && !m.active ? Theme.ringWidth : 0
        border.color: Theme.c.primary
        Behavior on width { NumberAnimation { duration: Theme.timeSwitch; easing.type: Theme.easing } }
    }
    Smile { visible: area.containsMouse }
    MouseArea {
        id: area; anchors { fill: parent; leftMargin: -Theme.wsSpacing / 2; rightMargin: -Theme.wsSpacing / 2 }
        hoverEnabled: true; cursorShape: Qt.PointingHandCursor
        onClicked: m.clicked()
    }
}
