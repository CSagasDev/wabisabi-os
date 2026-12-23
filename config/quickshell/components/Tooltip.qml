import QtQuick
import Wabi
import Quickshell
import qs.services

// help bubble (tooltip): small window under a bar piece while the mouse is over it. It goes inside a
// LazyLoader (it exists only while visible) and does not receive the mouse. It is not touched, so it has no smile.
// Same surface as a panel, with the border of the pieces (Theme.line) because it floats over the wallpaper and not over a panel;
// the text is centered by its drawing (Centered) like the rest of the desktop. Even width and height.
PopupWindow {
    id: g
    required property var host
    required property Item anchorItem
    property string text: ""
    anchor.window: host
    anchor.rect.x: Math.round(Math.max(Theme.screenMargin, Math.min(host.width - width - Theme.screenMargin, anchorItem.mapToItem(null, 0, 0).x + anchorItem.width / 2 - width / 2)))
    // under the bar, or over it when the bar is at the bottom (then it grows upwards)
    anchor.rect.y: Theme.barAtBottom ? -Theme.panelGap : host.height + Theme.panelGap
    anchor.gravity: Theme.barAtBottom ? (Edges.Top | Edges.Right) : (Edges.Bottom | Edges.Right)
    implicitWidth: Math.ceil((t.implicitWidth + 2 * Theme.gapLarge) / 2) * 2
    implicitHeight: Theme.tooltipHeight
    color: "transparent"
    visible: true
    mask: Region {}
    Rectangle {
        id: frame
        anchors.fill: parent; radius: Theme.radiusControl
        color: Qt.alpha(Theme.c.surface, Theme.surfaceAlpha("panels")); border.width: Theme.borderWidth; border.color: Theme.line
        Centered {
            id: t; box: frame; asText: true
            text: g.text; textFormat: Text.PlainText
            font.family: Theme.fontFamily; font.pixelSize: Theme.fontText; color: Theme.c.text
        }
    }
}
