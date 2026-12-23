import QtQuick
import QtQuick.Window

// bubble: circle (or pill) with an icon, text or image. In the bar it goes over the wallpaper; with
// inPanel: true it takes the tone and border of the panel pieces (arrows, music controls, mute, ✕).
// ACTIVE also answers the mouse: lighter fill and the smile in the dark text color.
Item {
    id: b
    property string text: ""
    property string image: ""
    property string family: Theme.iconFont
    property int size: Theme.iconSize
    property int diameter: Theme.bubble     // always even
    property bool active: false
    property bool dim: false
    property bool pill: false
    property bool background: true
    property bool inPanel: false
    property bool bold: false
    // bar workspaces: "ring" = seen on the other monitor (2 px primary ring, no color fill);
    // "dot" = has windows (a Theme.dotSize dot under the number). With dotSlot the number goes up 1 px in ALL
    // workspace bubbles, with or without dot, so the numbers stay on the same line:
    // number 6–16, dot 18–20 and the smile 22–24 → 2 px free between each.
    property bool ring: false
    property color ringColor: Theme.c.primary     // another color to warn (high Claude usage: amber or red)
    property bool dot: false
    property bool dotSlot: false
    property color tint: Theme.c.text
    // otherClicks: also right click, middle click and wheel (tray icons). If not, the wheel passes through
    // so the panel that contains it can scroll.
    property bool otherClicks: false
    readonly property bool hovered: area.containsMouse     // to change the image with the mouse over (Claude logo)
    signal clicked()
    signal rightClicked()
    signal middleClicked()
    signal wheeled(int delta, bool horizontal)
    implicitWidth: pill ? Math.ceil((label.implicitWidth + diameter) / 2) * 2 : diameter
    implicitHeight: diameter
    Rectangle {
        anchors.fill: parent; radius: height / 2 * Theme.round
        visible: b.background || b.active || b.ring
        color: b.active ? (area.containsMouse ? Theme.fillActiveHover : Theme.c.primary)
             : b.inPanel ? (area.containsMouse ? Theme.fillHover : Theme.fill)
             : !b.background ? "transparent"                    // inside an island: only the ring, if it has one
             : Qt.alpha(Theme.c.container_high, Theme.surfaceAlpha("bar") * (b.dim ? 0.7 : 1))   // dim: 0.6 with the factory 0.85
        border.width: b.active ? 0 : (b.ring ? Theme.ringWidth : (b.inPanel ? Theme.borderWidth : 0))
        border.color: b.ring ? b.ringColor : Theme.line
        Behavior on color { ColorAnimation { duration: Theme.timeSwitch } }
    }
    Item { id: textBox; width: parent.width; height: parent.height - (b.dotSlot ? 2 : 0) }
    Centered {
        id: label
        box: textBox
        visible: b.image === ""
        text: b.text
        font.family: b.family; font.pixelSize: b.size; font.bold: b.bold
        color: b.active ? Theme.c.on_primary : (area.containsMouse ? Theme.c.primary
               : (b.dim ? Qt.alpha(Theme.c.text_dim, 0.55) : b.tint))
        Behavior on color { ColorAnimation { duration: Theme.timeSwitch } }
    }
    Image {
        anchors.centerIn: parent
        visible: b.image !== ""
        source: b.image
        sourceSize.width: Theme.iconSize * (Screen.devicePixelRatio || 1); sourceSize.height: Theme.iconSize * (Screen.devicePixelRatio || 1)
        width: Theme.iconSize; height: Theme.iconSize
    }
    Rectangle {
        visible: b.dot
        width: Theme.dotSize; height: Theme.dotSize; radius: Theme.dotSize / 2
        x: (parent.width - width) / 2; y: parent.height - Theme.dotBottom
        color: b.active ? Theme.c.on_primary : Theme.c.text
    }
    // with a ring, the smile goes INSIDE it (2 px of air) so the ring (a warning color) is never covered
    Smile {
        visible: area.containsMouse
        tint: b.active ? Theme.c.on_primary : Theme.c.primary
        anchors.margins: b.ring && !b.active ? Theme.ringWidth + 2 : 0
    }
    MouseArea {
        id: area; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
        acceptedButtons: b.otherClicks ? (Qt.LeftButton | Qt.RightButton | Qt.MiddleButton) : Qt.LeftButton
        onClicked: m => {
            if (m.button === Qt.RightButton) b.rightClicked();
            else if (m.button === Qt.MiddleButton) b.middleClicked();
            else b.clicked();
        }
        onWheel: w => {
            if (!b.otherClicks) { w.accepted = false; return }
            const horizontal = w.angleDelta.x !== 0 && w.angleDelta.y === 0;
            b.wheeled(horizontal ? w.angleDelta.x : w.angleDelta.y, horizontal);
        }
    }
}
