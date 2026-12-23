import QtQuick

// slider (0–1) ONLY for what is dragged (volume, microphone, volume per app): the ProgressBar
// with a knob. To show a level without touching it there is ProgressBar.
Item {
    id: dz
    property real value: 0
    signal moved(real v)
    implicitHeight: 18
    ProgressBar { anchors.verticalCenter: parent.verticalCenter; width: parent.width; value: dz.value }
    Rectangle {         // knob
        width: Theme.knob; height: Theme.knob; radius: Theme.knob / 2 * Theme.round; color: Theme.c.text
        anchors.verticalCenter: parent.verticalCenter
        x: Math.round(Math.max(0, Math.min(dz.width - width, dz.width * Math.min(1, dz.value) - width / 2)))
        Smile { visible: md.containsMouse || md.pressed }
    }
    MouseArea {
        id: md
        anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
        function set(m) { dz.moved(Math.max(0, Math.min(1, m.x / dz.width))) }
        onPressed: m => set(m)
        onPositionChanged: m => { if (pressed) set(m) }
    }
}
