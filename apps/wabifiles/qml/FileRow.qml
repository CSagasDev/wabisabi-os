import QtQuick
import QtQuick.Layouts
import Wabi
import "kinds.js" as Kinds

// a row of the list view: the icon in its tinted square (or the picture itself, small), the name, the size and the
// date in their columns. The menu's flavor: the current one keeps a soft fill and the smile; the chosen ones a tinted
// fill and the primary bar on the left.
Item {
    id: r
    required property var item
    property bool current: false
    property bool chosen: false
    property bool cut: false                 // waiting to be moved: it looks faded
    property real sizeWidth: 100
    property real dateWidth: 160
    property string dateText: ""
    property string sizeText: ""
    signal pressed(var mouse)
    signal opened()
    signal menu(real x, real y)
    implicitHeight: Theme.rowHeight
    readonly property bool marked: hover.containsMouse || current || chosen
    opacity: cut ? 0.5 : 1

    Rectangle {
        anchors.fill: parent; radius: Theme.radiusControl
        color: r.chosen ? (hover.containsMouse ? Theme.fillSelectedHover : Theme.fillSelected)
             : (hover.containsMouse || r.current ? Theme.fill : "transparent")
        Behavior on color { ColorAnimation { duration: Theme.timeSwitch } }
    }
    Rectangle {
        visible: r.chosen
        anchors { left: parent.left; verticalCenter: parent.verticalCenter }
        width: Theme.ringWidth + 1; height: parent.height - Theme.gapLarge * 2
        radius: width / 2; color: Theme.c.primary
    }
    RowLayout {
        anchors { fill: parent; leftMargin: Theme.controlMargin; rightMargin: Theme.controlMargin }
        spacing: Theme.gapLarge
        Rectangle {
            implicitWidth: Theme.launcherTile; implicitHeight: Theme.launcherTile
            radius: Theme.radiusControl
            color: thumb.status === Image.Ready ? "transparent"
                 : r.marked || r.item.dir ? Qt.alpha(Theme.c.primary, 0.22) : Qt.alpha(Theme.c.text, 0.06)
            clip: true
            Centered {
                visible: thumb.status !== Image.Ready; box: parent
                text: Kinds.iconOf(r.item) + (r.item.link ? "" : "")
                font.family: Theme.iconFont; font.pixelSize: Theme.iconSizeRow
                color: r.marked || r.item.dir ? Theme.c.primary : Theme.c.text_dim
            }
            Image {
                id: thumb
                anchors.fill: parent
                visible: status === Image.Ready
                source: Kinds.hasThumb(r.item) ? "file://" + r.item.path : ""
                sourceSize: Qt.size(Theme.launcherTile * 2, Theme.launcherTile * 2)
                fillMode: Image.PreserveAspectCrop; asynchronous: true; cache: true
            }
        }
        Label {
            Layout.fillWidth: true; elide: Text.ElideMiddle
            text: r.item.name + (r.item.link ? "  󰌹" : "")
            strong: r.chosen
            color: r.marked ? Theme.c.primary : (r.item.hidden ? Theme.c.text_dim : Theme.c.text)
            Behavior on color { ColorAnimation { duration: Theme.timeSwitch } }
        }
        Note { Layout.preferredWidth: r.sizeWidth; horizontalAlignment: Text.AlignRight; text: r.sizeText }
        Note { Layout.preferredWidth: r.dateWidth; horizontalAlignment: Text.AlignRight; text: r.dateText }
    }
    Smile { visible: r.current || hover.containsMouse; radius: Theme.radiusControl }
    MouseArea {
        id: hover
        anchors.fill: parent; hoverEnabled: true
        acceptedButtons: Qt.LeftButton | Qt.RightButton
        onPressed: m => { r.pressed(m); if (m.button === Qt.RightButton) r.menu(m.x, m.y) }
        onDoubleClicked: m => { if (m.button === Qt.LeftButton) r.opened() }
    }
}
