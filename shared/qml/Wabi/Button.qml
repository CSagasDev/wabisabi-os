import QtQuick

// text button of the panels: a lighter tone than the background and a thin primary border, so it stands out even with
// light in front. Active (Do Not Disturb on, chosen mode…) = filled with the primary and bold; it also answers the mouse
// (lighter fill and the smile in the dark text color). Danger = fixed red (never matugen's error). Even width and height.
// With "icon" the icon goes on top and the text below (52 high): for side-by-side options with long names.
// tinted = a quieter way to stand apart from the neutral ones: primary tint and primary text (operators of the calculator).
// fontSize: letters bigger than the normal text (keypad). byInk: center the text by its drawing and not by the capital
// "H" (for symbols like × ÷ − ( ) that have no baseline of their own; digits and words keep the capital).
Item {
    id: bt
    property string text: ""
    property string icon: ""
    property bool active: false
    property bool danger: false
    property bool tinted: false
    property int fontSize: Theme.fontText
    property bool byInk: false
    property int margin: Theme.controlMargin   // on each side of the text (Theme.controlMarginSmall in small buttons, e.g. the wifi band)
    signal clicked()
    property bool hovered: ma.containsMouse    // not readonly: the render tests can force it
    readonly property color accent: active ? Theme.c.on_primary : (danger ? Theme.fixedRed : Theme.c.primary)
    implicitWidth: Math.ceil((label.implicitWidth + 2 * margin) / 2) * 2
    implicitHeight: icon !== "" ? Theme.controlHeightIcon : Theme.controlHeight
    Rectangle {
        anchors.fill: parent; radius: Theme.radiusControl
        color: bt.active ? (bt.hovered ? Theme.fillActiveHover : Theme.c.primary)
             : bt.danger ? (bt.hovered ? Theme.fillDangerHover : Theme.fillDanger)
             : bt.tinted ? (bt.hovered ? Theme.fillSelectedHover : Theme.fillSelected)
             : (bt.hovered ? Theme.fillHover : Theme.fill)
        border.width: Theme.borderWidth
        border.color: bt.active ? (bt.hovered ? Theme.fillActiveHover : Theme.c.primary) : (bt.danger ? Theme.lineDanger : Theme.line)
    }
    readonly property color textTint: active ? Theme.c.on_primary : (danger ? Theme.fixedRed : (tinted || hovered ? Theme.c.primary : Theme.c.text))
    Item {          // icon: 8 on top, 18 box
        visible: bt.icon !== ""
        y: 8; width: parent.width; height: 18
        Centered { text: bt.icon; font.family: Theme.iconFont; font.pixelSize: Theme.iconSizeBig; color: bt.textTint }
    }
    Item {          // text: the whole button, or the 16 box under the icon (8 at the bottom)
        y: bt.icon !== "" ? 28 : 0; width: parent.width; height: bt.icon !== "" ? 16 : parent.height
        Centered {
            id: label; asText: !bt.byInk
            text: bt.text; font.family: Theme.iconFont; font.pixelSize: bt.fontSize; font.bold: bt.active; color: bt.textTint
        }
    }
    Smile { visible: bt.hovered; radius: Theme.radiusControl; tint: bt.accent }
    MouseArea { id: ma; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: bt.clicked() }
}
