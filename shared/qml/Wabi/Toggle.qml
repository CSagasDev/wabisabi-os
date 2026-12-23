import QtQuick

// on/off switch (wifi, Bluetooth). Off, it carries the border of the panel pieces so it can be noticed; on, it also
// answers the mouse (lighter fill and the smile in the dark text color).
Rectangle {
    id: it
    property bool active: false
    signal clicked()
    implicitWidth: 36; implicitHeight: 20; radius: 10 * Theme.round
    color: active ? (mi.containsMouse ? Theme.fillActiveHover : Theme.c.primary) : (mi.containsMouse ? Theme.fillHover : Theme.fill)
    border.width: active ? 0 : Theme.borderWidth; border.color: Theme.line
    Rectangle {
        width: 16; height: 16; radius: 8 * Theme.round; y: 2
        x: it.active ? it.width - width - 2 : 2
        color: it.active ? Theme.c.on_primary : Theme.c.text
        Behavior on x { NumberAnimation { duration: Theme.timeSwitch } }
    }
    Smile { visible: mi.containsMouse; tint: it.active ? Theme.c.on_primary : Theme.c.primary }
    MouseArea { id: mi; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: it.clicked() }
}
