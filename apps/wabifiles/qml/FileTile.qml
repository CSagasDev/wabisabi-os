import QtQuick
import Wabi
import "kinds.js" as Kinds

// a square of the grid view: the picture itself (pictures get a thumbnail) or the big icon, and the name under it,
// in up to two lines. Current, chosen and the smile, like the rows.
Item {
    id: t
    required property var item
    property bool current: false
    property bool chosen: false
    property bool cut: false
    signal pressed(var mouse)
    signal opened()
    signal menu(real x, real y)
    readonly property bool marked: hover.containsMouse || current || chosen
    opacity: cut ? 0.5 : 1

    Rectangle {
        anchors { fill: parent; margins: Theme.gapSmall }
        radius: Theme.radiusCard
        color: t.chosen ? (hover.containsMouse ? Theme.fillSelectedHover : Theme.fillSelected)
             : (hover.containsMouse || t.current ? Theme.fill : "transparent")
        border.width: t.chosen ? Theme.borderWidth : 0; border.color: Theme.lineSelected
        Behavior on color { ColorAnimation { duration: Theme.timeSwitch } }
    }
    Item {
        id: pic
        anchors { top: parent.top; topMargin: Theme.gapLarge; horizontalCenter: parent.horizontalCenter }
        width: parent.width - Theme.gapLarge * 2; height: width * 0.62
        Rectangle {
            anchors.centerIn: parent
            visible: thumb.status !== Image.Ready
            width: Math.min(parent.width, parent.height); height: width
            radius: Theme.radiusCard
            color: t.marked || t.item.dir ? Qt.alpha(Theme.c.primary, 0.18) : Qt.alpha(Theme.c.text, 0.05)
            Centered {
                box: parent
                text: Kinds.iconOf(t.item)
                font.family: Theme.iconFont; font.pixelSize: parent.width * 0.45
                color: t.marked || t.item.dir ? Theme.c.primary : Theme.c.text_dim
            }
        }
        Image {
            id: thumb
            anchors.fill: parent
            visible: status === Image.Ready
            source: Kinds.hasThumb(t.item) ? "file://" + t.item.path : ""
            sourceSize: Qt.size(width * 2, height * 2)
            fillMode: Image.PreserveAspectFit; asynchronous: true; cache: true
        }
    }
    Label {
        anchors { top: pic.bottom; topMargin: Theme.gapMedium; left: parent.left; right: parent.right; margins: Theme.gapMedium }
        horizontalAlignment: Text.AlignHCenter
        text: t.item.name
        wrapMode: Text.WrapAnywhere; maximumLineCount: 2; elide: Text.ElideRight
        strong: t.chosen
        color: t.marked ? Theme.c.primary : (t.item.hidden ? Theme.c.text_dim : Theme.c.text)
    }
    Smile { visible: t.current || hover.containsMouse; radius: Theme.radiusCard }
    MouseArea {
        id: hover
        anchors.fill: parent; hoverEnabled: true
        acceptedButtons: Qt.LeftButton | Qt.RightButton
        onPressed: m => { t.pressed(m); if (m.button === Qt.RightButton) t.menu(m.x, m.y) }
        onDoubleClicked: m => { if (m.button === Qt.LeftButton) t.opened() }
    }
}
