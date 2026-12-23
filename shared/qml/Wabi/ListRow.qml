import QtQuick
import QtQuick.Layouts

// list row of the panels (device, network, app…), with the menu's flavor: no box of its own; the mouse gives it a soft
// fill and the smile; the chosen one (connected, in use, open) keeps a tinted fill, the primary bar on its left and its
// name in bold primary. The icon goes in a tinted square (or an app's own picture); "trailing" on the right.
// Corners of Theme.radiusControl: the smile uses that radius.
Item {
    id: f
    property string icon: ""
    property string image: ""            // an app's icon (a file); when there is one it goes instead of "icon"
    property string trailing: ""         // on the right: "›" for what opens more, or a hint
    property string text: ""
    property string detail: ""
    property bool highlighted: false
    signal clicked()
    readonly property bool marked: mf.containsMouse || highlighted
    Layout.fillWidth: true
    implicitHeight: Theme.rowHeight

    Rectangle {
        anchors.fill: parent; radius: Theme.radiusControl
        color: f.highlighted ? (mf.containsMouse ? Theme.fillSelectedHover : Theme.fillSelected)
             : (mf.containsMouse ? Theme.fill : "transparent")
        Behavior on color { ColorAnimation { duration: Theme.timeSwitch } }
    }
    Rectangle {          // the bar of the chosen one
        visible: f.highlighted
        anchors { left: parent.left; verticalCenter: parent.verticalCenter }
        width: Theme.ringWidth + 1; height: parent.height - Theme.gapLarge * 2
        radius: width / 2; color: Theme.c.primary
    }
    RowLayout {
        anchors { fill: parent; leftMargin: Theme.controlMargin; rightMargin: Theme.controlMargin }
        spacing: Theme.gapLarge
        Rectangle {          // the icon, in its tinted square
            implicitWidth: Theme.launcherTile; implicitHeight: Theme.launcherTile
            radius: Theme.radiusControl
            color: f.image !== "" ? "transparent" : (f.marked ? Qt.alpha(Theme.c.primary, 0.22) : Qt.alpha(Theme.c.text, 0.06))
            Behavior on color { ColorAnimation { duration: Theme.timeSwitch } }
            Centered {
                visible: f.image === ""; box: parent
                text: f.icon; font.family: Theme.iconFont; font.pixelSize: Theme.iconSizeRow
                color: f.marked ? Theme.c.primary : Theme.c.text_dim
            }
            Image {
                visible: f.image !== ""; anchors.centerIn: parent
                width: Theme.iconSizeRow + Theme.gapSmall * 2; height: width
                source: f.image; asynchronous: true; smooth: true
                sourceSize: Qt.size(width * 2, height * 2); fillMode: Image.PreserveAspectFit
            }
        }
        ColumnLayout {
            Layout.fillWidth: true
            spacing: 0
            Label {
                Layout.fillWidth: true; elide: Text.ElideRight
                text: f.text; strong: f.highlighted
                color: f.marked ? Theme.c.primary : Theme.c.text
                Behavior on color { ColorAnimation { duration: Theme.timeSwitch } }
            }
            Note { visible: f.detail !== ""; Layout.fillWidth: true; elide: Text.ElideRight; text: f.detail }
        }
        Label { visible: f.trailing !== ""; text: f.trailing; color: f.marked ? Theme.c.primary : Theme.c.text_dim }
    }
    Smile { visible: f.marked; radius: Theme.radiusControl }
    MouseArea { id: mf; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: f.clicked() }
}
