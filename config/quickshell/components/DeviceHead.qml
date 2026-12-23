import QtQuick
import QtQuick.Layouts
import Wabi

// a section's head in a panel (Sound: Output, Microphone): its name in bold, the device in a dim tone and, when it folds
// (compact and there are others), ⌄ to unfold them; a click emits toggled().
Item {
    id: head
    property string title
    property string device
    property bool many: false
    property bool open: false
    signal toggled()
    property bool compact: false
    readonly property bool folds: compact && many
    Layout.fillWidth: true; Layout.topMargin: Theme.gapSmall
    implicitHeight: headRow.implicitHeight
    RowLayout {
        id: headRow
        anchors { left: parent.left; right: parent.right }
        spacing: Theme.gapMedium
        Subtitle { text: head.title; Layout.topMargin: 0 }
        Label { text: head.device; color: headHover.containsMouse ? Theme.c.primary : Theme.c.text_dim; elide: Text.ElideRight; Layout.fillWidth: true
                Behavior on color { ColorAnimation { duration: Theme.timeSwitch } } }
        Label {
            visible: head.folds
            text: "󰅀"; font.family: Theme.iconFont; font.pixelSize: Theme.iconSize
            color: headHover.containsMouse || head.open ? Theme.c.primary : Theme.c.text_dim
            rotation: head.open ? 180 : 0
            Behavior on rotation { NumberAnimation { duration: Theme.timeSwitch; easing.type: Theme.easing } }
        }
    }
    MouseArea { id: headHover; anchors.fill: parent; enabled: head.folds; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                onClicked: head.toggled() }
}
