import QtQuick
import QtQuick.Layouts

// island: one translucent pill with a 1 px border that groups pieces of the bar (workspaces, music, clock, status).
// Its pieces go without their own background; the one with the mouse lights up and carries the smile.
// Opacity from the theme ("bar" element), so Settings can make it more or less transparent.
// It comes in (when the bar starts, after "cascade" ms, and every time it shows again, like the song's): it drops from the
// bar's edge and appears.
Rectangle {
    id: island
    default property alias content: row.data
    property alias spacing: row.spacing
    implicitWidth: row.implicitWidth + Theme.islandPadding * 2
    implicitHeight: Theme.islandHeight
    radius: Theme.islandRadius
    color: Qt.alpha(Theme.c.surface, Theme.surfaceAlpha("bar"))
    border.width: Theme.borderWidth; border.color: Theme.lineIsland
    RowLayout { id: row; anchors.centerIn: parent; spacing: Theme.islandSpacing }

    property int cascade: 0
    property real drop: 0
    transform: Translate { y: island.drop }
    function arrive() { enter.restart() }
    Component.onCompleted: arrive()
    onVisibleChanged: if (visible) arrive()
    SequentialAnimation {
        id: enter
        ScriptAction { script: { island.opacity = 0; island.drop = (Theme.barAtBottom ? 1 : -1) * Theme.gapLarge } }
        PauseAnimation { duration: island.cascade }
        ParallelAnimation {
            NumberAnimation { target: island; property: "opacity"; to: 1; duration: Theme.timeFade; easing.type: Theme.easing }
            NumberAnimation { target: island; property: "drop"; to: 0; duration: Theme.timeFade; easing.type: Theme.easing }
        }
    }
}
