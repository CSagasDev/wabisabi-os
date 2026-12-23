import QtQuick
import Wabi
import QtQuick.Layouts
import QtQuick.Window
import Quickshell.Services.Notifications
import qs.services

// card of a notification, in the panel and in the popups: app and time, title and text; if the notification brings them,
// a 32 icon (or photo) and the app's buttons. Click on the card = the app's main action (or mark it read).
// Critical ones go with title, text and border in the fixed red (Theme.fixedRed, never matugen's error) and with a
// thicker border: they carry a shape, not just the color.
// It comes in: a popup slides in from the right; in the panel the cards arrive one after the other (cascade = its delay).
Rectangle {
    id: t
    required property var notif
    property bool popup: false
    readonly property bool hasIcon: (notif.icon || "") !== ""
    readonly property var actions: notif.actions || []
    // critical: critical urgency of the real notification; in samples (no real notification), a title that starts with "!"
    readonly property bool sampleCritical: !notif.n && (notif.title || "").startsWith("!")
    readonly property bool critical: notif.critical === true || sampleCritical
                                     || (!!notif.n && notif.n.urgency === NotificationUrgency.Critical)
    readonly property color accent: critical ? Theme.fixedRed : Theme.c.primary
    property int cascade: -1               // ≥ 0: it comes in after that many ms
    property real shift: cascade >= 0 ? (popup ? Theme.cardWidth / 3 : Theme.gapLarge) : 0
    transform: Translate { x: t.shift }
    // a popup only slides (its opacity is the popups' own: they fade when leaving); in the panel it also appears
    opacity: cascade >= 0 && !popup ? 0 : 1
    Component.onCompleted: if (cascade >= 0) (popup ? slideOnly : arrive).start()
    NumberAnimation { id: slideOnly; target: t; property: "shift"; to: 0; duration: Theme.timeFade; easing.type: Theme.easing }
    SequentialAnimation {
        id: arrive
        PauseAnimation { duration: Math.max(0, t.cascade) }
        ParallelAnimation {
            NumberAnimation { target: t; property: "opacity"; to: 1; duration: Theme.timeFade; easing.type: Theme.easing }
            NumberAnimation { target: t; property: "shift"; to: 0; duration: Theme.timeFade; easing.type: Theme.easing }
        }
    }
    implicitWidth: Theme.cardWidth
    implicitHeight: Math.ceil((Math.max(colT.implicitHeight, hasIcon ? Theme.bubbleBig : 0) + 2 * Theme.cardPadding) / 2) * 2   // even height
    radius: Theme.radiusCard
    color: popup ? Qt.alpha(Theme.c.surface, Theme.surfaceAlpha("notifications")) : (zone.containsMouse ? Theme.fill : Theme.fillCard)
    border.width: critical ? 2 * Theme.borderWidth : Theme.borderWidth
    border.color: critical ? Theme.lineDanger : Theme.lineIsland
    Behavior on color { ColorAnimation { duration: Theme.timeSwitch } }
    // goes first (below) so the app's buttons and the ✕ receive their own click
    MouseArea { id: zone; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: Notifications.open(t.notif.id) }
    Rectangle {         // unread: dot at the height of the app line
        visible: !t.notif.read
        width: Theme.statusDot; height: Theme.statusDot; radius: Theme.statusDot / 2; color: t.accent
        x: Theme.gapMedium; y: Math.round(colT.y + appLine.y + (appLine.height - height) / 2)
    }
    Image {
        id: appImage
        visible: t.hasIcon
        source: t.notif.icon || ""
        x: 20; y: Theme.cardPadding; width: Theme.bubbleBig; height: Theme.bubbleBig
        sourceSize.width: Theme.bubbleBig * (Screen.devicePixelRatio || 1); sourceSize.height: Theme.bubbleBig * (Screen.devicePixelRatio || 1)
        fillMode: Image.PreserveAspectFit
        asynchronous: true
    }
    ColumnLayout {
        id: colT
        anchors { left: t.hasIcon ? appImage.right : parent.left; right: closeButton.left; top: parent.top
                  topMargin: Theme.cardPadding; rightMargin: Theme.gapMedium; leftMargin: t.hasIcon ? Theme.gapLarge : 20 }
        spacing: Theme.gapTiny
        Note { id: appLine; text: t.notif.app + "  ·  " + Clock.ago(t.notif.time); color: Theme.c.outline
               elide: Text.ElideRight; Layout.fillWidth: true }
        // plain text: a notification must not be able to bring formatting or load images from the internet
        Label { text: t.sampleCritical ? t.notif.title.slice(1).trim() : t.notif.title
                color: t.critical ? Theme.fixedRed : (t.notif.read ? Theme.c.text_dim : Theme.c.text)
                strong: !t.notif.read; elide: Text.ElideRight; Layout.fillWidth: true }
        Label { text: t.notif.body; color: t.critical ? Qt.alpha(Theme.fixedRed, 0.85) : Theme.c.text_dim
                wrapMode: Text.Wrap; maximumLineCount: 2; elide: Text.ElideRight; Layout.fillWidth: true }
        RowLayout {
            visible: t.actions.length > 0
            Layout.topMargin: Theme.gap; spacing: Theme.gap
            Repeater {
                model: t.actions
                Button { required property var modelData; text: modelData.text
                         onClicked: Notifications.action(t.notif.id, modelData.id) }
            }
        }
    }
    Bubble {
        id: closeButton; text: "󰅖"; size: Theme.fontText; inPanel: true
        anchors { right: parent.right; top: parent.top; margins: Theme.gapMedium }
        onClicked: Notifications.dismiss(t.notif.id)
    }
    Smile { visible: zone.containsMouse; radius: t.radius; tint: t.accent }
}
