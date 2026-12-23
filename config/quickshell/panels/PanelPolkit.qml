import QtQuick
import QtQuick.Effects
import QtQuick.Layouts
import Quickshell
import Quickshell.Wayland
import Wabi
import qs.components
import qs.services

// the password window: everything dims and, in the middle, an island with what is asked (the app's message and,
// small, its permission), the password field and Cancel / Allow. Enter allows · Esc cancels. A wrong password says so
// and lets you try again. It closes by itself when polkit is done (allowed or cancelled).
PanelWindow {
    id: win
    required property var openScreen
    required property var flow
    property bool preview: false
    screen: openScreen
    anchors { top: true; bottom: true; left: true; right: true }
    exclusionMode: ExclusionMode.Ignore
    color: "transparent"
    WlrLayershell.namespace: "wabi-polkit"
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.keyboardFocus: WlrKeyboardFocus.Exclusive

    property bool checking: false            // sent: waiting for polkit's answer
    Connections {
        target: win.flow
        ignoreUnknownSignals: true
        function onFailedChanged() { win.checking = false; if (win.flow.failed) shake.restart() }
        function onIsResponseRequiredChanged() { if (win.flow.isResponseRequired) { win.checking = false; field.focusIt() } }
    }
    function allow() {
        if (checking || !flow.isResponseRequired) return;
        checking = true;
        flow.submit(field.text);
        field.clear();
        if (preview) checking = false;
    }
    function cancel() { flow.cancelAuthenticationRequest() }
    // "Password:" from polkit (PAM's word, in English) → Wabi's word
    readonly property string hint: /^\s*(password|contraseña)\s*:?\s*$/i.test(flow.inputPrompt || "") || !flow.inputPrompt
                                   ? I18n.t("lock.password") : String(flow.inputPrompt).replace(/:\s*$/, "")

    Rectangle {
        anchors.fill: parent
        color: Qt.alpha("black", 0.45)
        opacity: 0
        Component.onCompleted: opacity = 1
        Behavior on opacity { NumberAnimation { duration: Theme.timeFade; easing.type: Theme.easing } }
        MouseArea { anchors.fill: parent }  // clicks outside do nothing: it waits for an answer
    }

    RectangularShadow {
        anchors.fill: island
        radius: island.radius; blur: Theme.lockMargin; spread: 0
        offset.y: Theme.gapMedium
        color: Qt.alpha("black", 0.35)
        opacity: island.opacity
    }
    Rectangle {
        id: island
        anchors.centerIn: parent
        anchors.horizontalCenterOffset: shakeX
        property real shakeX: 0
        width: Theme.launcherWidth
        height: content.implicitHeight + Theme.panelPadding * 2
        radius: Theme.radiusPanel
        color: Qt.alpha(Theme.c.surface, Math.max(0.92, Theme.surfaceAlpha("panels")))
        border.width: Theme.borderWidth; border.color: Theme.lineIsland
        property real rise: Theme.gapLarge
        anchors.verticalCenterOffset: rise
        opacity: 0
        // the field takes the keys at once, and again a moment later: the window appears by itself, over another app
        Component.onCompleted: { opacity = 1; rise = 0; field.focusIt(); Qt.callLater(() => field.focusIt()) }
        Behavior on opacity { NumberAnimation { duration: Theme.timeFade; easing.type: Theme.easing } }
        Behavior on rise { NumberAnimation { duration: Theme.timeFade; easing.type: Theme.easing } }
        // a wrong password: the island shakes a little
        SequentialAnimation {
            id: shake
            NumberAnimation { target: island; property: "shakeX"; to: -Theme.gapMedium; duration: 50 }
            NumberAnimation { target: island; property: "shakeX"; to: Theme.gapMedium; duration: 80 }
            NumberAnimation { target: island; property: "shakeX"; to: -Theme.gapSmall; duration: 70 }
            NumberAnimation { target: island; property: "shakeX"; to: 0; duration: 60 }
        }
        Rectangle {          // a breath of the primary at the top
            anchors { left: parent.left; right: parent.right; top: parent.top }
            height: Theme.sealSize * 3; radius: parent.radius
            gradient: Gradient {
                GradientStop { position: 0; color: Qt.alpha(Theme.c.primary, 0.08) }
                GradientStop { position: 1; color: "transparent" }
            }
        }

        ColumnLayout {
            id: content
            anchors { left: parent.left; right: parent.right; top: parent.top; margins: Theme.panelPadding }
            spacing: Theme.gapLarge
            RowLayout {
                spacing: Theme.gapLarge
                Rectangle {
                    implicitWidth: Theme.sealSize; implicitHeight: Theme.sealSize
                    radius: Theme.radiusControl; color: Qt.alpha(Theme.c.primary, 0.22)
                    Label { anchors.centerIn: parent; text: "󰒃"; font.family: Theme.iconFont; font.pixelSize: Theme.iconSizeBig * 1.5; color: Theme.c.primary }
                }
                ColumnLayout {
                    spacing: 0
                    Label { text: I18n.t("polkit.title"); strong: true; font.pixelSize: Theme.fontTitle }
                    Note { text: win.preview ? I18n.t("polkit.preview_note") : I18n.t("polkit.subtitle") }
                }
            }
            Label {
                Layout.fillWidth: true
                text: win.flow.message || ""
                wrapMode: Text.WordWrap
            }
            Note {
                Layout.fillWidth: true
                text: win.flow.actionId || ""
                elide: Text.ElideMiddle
                visible: text !== ""
            }
            RowLayout {
                Layout.fillWidth: true
                spacing: Theme.gapMedium
                Label { text: Theme.promptSymbol; color: Theme.c.primary; strong: true; font.pixelSize: Theme.fontSub }
                SearchField {
                    id: field
                    Layout.fillWidth: true
                    icon: "󰌾"; password: !win.flow.responseVisible
                    hint: win.hint
                    onAccepted: win.allow()
                    onEscaped: win.cancel()
                }
            }
            Label {
                Layout.fillWidth: true
                visible: text !== ""
                wrapMode: Text.WordWrap
                text: win.checking ? I18n.t("polkit.checking")
                    : win.flow.failed ? I18n.t("lock.wrong_password")
                    : (win.flow.supplementaryMessage || "")
                color: win.flow.failed || win.flow.supplementaryIsError ? Theme.fixedRed : Theme.c.text_dim
                strong: win.flow.failed
            }
            RowLayout {
                Layout.fillWidth: true
                spacing: Theme.gapSmall
                Row {
                    spacing: Theme.gapSmall
                    Keycap { text: "Enter" }
                    Note { anchors.verticalCenter: parent.verticalCenter; text: I18n.t("polkit.allow").toLowerCase() + "   " }
                    Keycap { text: "Esc" }
                    Note { anchors.verticalCenter: parent.verticalCenter; text: I18n.t("polkit.cancel").toLowerCase() }
                }
                Item { Layout.fillWidth: true }
                Button { text: I18n.t("polkit.cancel"); onClicked: win.cancel() }
                Button { text: I18n.t("polkit.allow"); active: true; onClicked: win.allow() }
            }
        }
    }
}
