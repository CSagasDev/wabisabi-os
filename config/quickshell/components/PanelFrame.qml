import QtQuick
import Wabi
import QtQuick.Layouts
import Quickshell
import Quickshell.Hyprland
import qs.services

// panel frame: popup window attached to its bubble; it grows with its content (cap Theme.panelMaxHeight, then it scrolls).
// A click outside closes it (HyprlandFocusGrab). "host" is the bar that opened it and "anchorItem" the bubble it hangs from.
// It comes in growing from the side of the bar (and appearing), with a breath of the primary at the top, like the menu.
PopupWindow {
    id: m
    required property var host
    required property Item anchorItem
    property int panelWidth: Theme.panelWidth
    default property alias contents: col.data
    signal dismissed()
    anchor.window: host
    anchor.rect.x: Math.round(Math.max(Theme.screenMargin, Math.min(host.width - panelWidth - Theme.screenMargin, anchorItem.mapToItem(null, 0, 0).x + anchorItem.width / 2 - panelWidth / 2)))
    // under the bar, or over it when the bar is at the bottom (then it grows upwards)
    anchor.rect.y: Theme.barAtBottom ? -Theme.panelGap : host.height + Theme.panelGap
    anchor.gravity: Theme.barAtBottom ? (Edges.Top | Edges.Right) : (Edges.Bottom | Edges.Right)
    implicitWidth: panelWidth
    implicitHeight: Math.min(Theme.panelMaxHeight, Math.ceil((col.implicitHeight + 2 * Theme.panelPadding) / 2) * 2)   // even height
    color: "transparent"
    visible: true
    HyprlandFocusGrab { windows: [m]; active: true; onCleared: m.dismissed() }
    Rectangle {
        id: frame
        anchors.fill: parent; radius: Theme.radiusPanel
        color: Qt.alpha(Theme.c.surface, Theme.surfaceAlpha("panels")); border.width: Theme.borderWidth; border.color: Theme.lineIsland
        // it comes in: grows a little from the bar's side and appears
        transformOrigin: Theme.barAtBottom ? Item.Bottom : Item.Top
        opacity: 0; scale: 0.96
        Component.onCompleted: { opacity = 1; scale = 1 }
        Behavior on opacity { NumberAnimation { duration: Theme.timeFade; easing.type: Theme.easing } }
        Behavior on scale { NumberAnimation { duration: Theme.timeFade; easing.type: Theme.easing } }
        Rectangle {          // a breath of the primary at the top
            anchors { left: parent.left; right: parent.right; top: parent.top; margins: Theme.borderWidth }
            height: Theme.sealSize * 3; radius: frame.radius
            gradient: Gradient {
                GradientStop { position: 0; color: Qt.alpha(Theme.c.primary, 0.08) }
                GradientStop { position: 1; color: "transparent" }
            }
        }
        Flickable {
            anchors { fill: parent; margins: Theme.panelPadding }
            contentHeight: col.implicitHeight; clip: true
            ColumnLayout { id: col; width: parent.width; spacing: Theme.panelSpacing }
        }
    }
}
