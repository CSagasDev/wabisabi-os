import QtQuick
import QtQuick.Effects
import QtQuick.Layouts
import Quickshell
import Quickshell.Wayland
import Wabi
import qs.components
import qs.services

// the capture bar: an island at the bottom of the screen. What (a region, a window, the whole screen) · photo or video ·
// for a video, the microphone and the sound of the computer · a timer. ← → what · Tab photo ⇄ video · Enter takes it ·
// Esc closes. The photo goes through scripts/wabi-screenshot (you draw on it in satty, it is saved and copied); the video
// through scripts/wabi-record (the red dot in the bar while it records; a click on it, or Print, stops it).
PanelWindow {
    id: win
    required property var openScreen
    signal dismissed()
    screen: openScreen
    anchors { top: true; bottom: true; left: true; right: true }
    exclusionMode: ExclusionMode.Ignore
    color: "transparent"
    WlrLayershell.namespace: "wabi-capture"
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.keyboardFocus: WlrKeyboardFocus.Exclusive

    readonly property var targets: [{ value: "region", icon: "󰆞", label: "capture.region" },
                                    { value: "window", icon: "󰖯", label: "capture.window" },
                                    { value: "screen", icon: "󰍹", label: "capture.screen" }]
    property string target: "region"
    property string kind: "photo"            // photo · video
    property bool mic: false
    property bool sound: true
    property int delay: 0

    function move(d) {
        const i = targets.findIndex(t => t.value === target);
        target = targets[(i + d + targets.length) % targets.length].value;
    }
    function go() {
        const wait = delay > 0 ? "sleep " + delay + "; " : "";
        if (kind === "photo") leave(() => System.run(wait + System.script("wabi-screenshot") + " " + target));
        else leave(() => System.run(wait + System.script("wabi-record") + " start " + target + (mic ? " mic" : "") + (sound ? " sound" : "")));
    }

    // ---- coming and going ----
    property bool leaving: false
    function leave(then) {
        if (leaving) return;
        leaving = true; island.opacity = 0; island.slide = Theme.gapLarge;
        bye.then = then; bye.restart();
    }
    Timer { id: bye; property var then: null; interval: Theme.timeFade; onTriggered: { win.dismissed(); if (then) then() } }

    Item {
        anchors.fill: parent
        focus: true
        Keys.onPressed: e => {
            if (e.key === Qt.Key_Left) win.move(-1);
            else if (e.key === Qt.Key_Right) win.move(1);
            else if (e.key === Qt.Key_Tab || e.key === Qt.Key_Backtab) win.kind = win.kind === "photo" ? "video" : "photo";
            else if (e.key === Qt.Key_Return || e.key === Qt.Key_Enter) win.go();
            else if (e.key === Qt.Key_Escape) win.leave(null);
            else return;
            e.accepted = true;
        }
        MouseArea { anchors.fill: parent; onClicked: win.leave(null) }      // a click outside closes

        RectangularShadow {
            anchors.fill: island
            radius: island.radius; blur: Theme.lockMargin; spread: 0
            offset.y: Theme.gapMedium
            color: Qt.alpha("black", 0.35)
            opacity: island.opacity
        }
        Rectangle {
            id: island
            anchors.horizontalCenter: parent.horizontalCenter
            y: parent.height - height - Theme.sealSize * 2 + slide
            width: content.implicitWidth + Theme.panelPadding * 2
            height: content.implicitHeight + Theme.panelPadding * 2
            radius: Theme.radiusPanel
            color: Qt.alpha(Theme.c.surface, Theme.surfaceAlpha("panels"))
            border.width: Theme.borderWidth; border.color: Theme.lineIsland
            // it comes in: from a bit lower and transparent
            property real slide: Theme.gapLarge
            opacity: 0
            Component.onCompleted: { opacity = 1; slide = 0 }
            Behavior on opacity { NumberAnimation { duration: Theme.timeFade; easing.type: Theme.easing } }
            Behavior on slide { NumberAnimation { duration: Theme.timeFade; easing.type: Theme.easing } }
            MouseArea { anchors.fill: parent }
            Rectangle {      // a breath of the primary at the top
                anchors { left: parent.left; right: parent.right; top: parent.top }
                height: parent.height / 2; radius: parent.radius
                gradient: Gradient {
                    GradientStop { position: 0; color: Qt.alpha(Theme.c.primary, 0.08) }
                    GradientStop { position: 1; color: "transparent" }
                }
            }

            ColumnLayout {
                id: content
                anchors.centerIn: parent
                spacing: Theme.gapLarge
                RowLayout {          // what · photo or video · take it
                    spacing: Theme.gapLarge
                    Seal {}
                    Row {
                        spacing: Theme.gapSmall
                        Repeater {
                            model: win.targets
                            Button {
                                required property var modelData
                                icon: modelData.icon; text: I18n.t(modelData.label)
                                active: win.target === modelData.value
                                onClicked: win.target = modelData.value
                            }
                        }
                    }
                    Rectangle { implicitWidth: Theme.borderWidth; implicitHeight: Theme.controlHeight; color: Theme.lineIsland }
                    Row {
                        spacing: Theme.gapSmall
                        Button { icon: "󰄀"; text: I18n.t("capture.photo"); active: win.kind === "photo"; onClicked: win.kind = "photo" }
                        Button { icon: "󰻃"; text: I18n.t("capture.video"); active: win.kind === "video"; onClicked: win.kind = "video" }
                    }
                    Rectangle { implicitWidth: Theme.borderWidth; implicitHeight: Theme.controlHeight; color: Theme.lineIsland }
                    Button {
                        icon: win.kind === "photo" ? "󰄀" : "󰑊"
                        text: I18n.t(win.kind === "photo" ? "capture.take" : "capture.record")
                        tinted: true; danger: win.kind === "video"
                        onClicked: win.go()
                    }
                }
                RowLayout {          // the options
                    spacing: Theme.gapLarge
                    Layout.alignment: Qt.AlignHCenter
                    Row {
                        spacing: Theme.gapMedium
                        opacity: win.kind === "video" ? 1 : 0.35
                        Behavior on opacity { NumberAnimation { duration: Theme.timeSwitch } }
                        Toggle { anchors.verticalCenter: parent.verticalCenter; active: win.mic; onClicked: if (win.kind === "video") win.mic = !win.mic }
                        Label { anchors.verticalCenter: parent.verticalCenter; text: "󰍬 " + I18n.t("capture.mic"); color: Theme.c.text_dim }
                        Item { width: Theme.gapLarge; height: 1 }
                        Toggle { anchors.verticalCenter: parent.verticalCenter; active: win.sound; onClicked: if (win.kind === "video") win.sound = !win.sound }
                        Label { anchors.verticalCenter: parent.verticalCenter; text: "󰕾 " + I18n.t("capture.sound"); color: Theme.c.text_dim }
                    }
                    Rectangle { implicitWidth: Theme.borderWidth; implicitHeight: Theme.controlHeight; color: Theme.lineIsland }
                    Label { text: "󰔛 " + I18n.t("capture.timer"); color: Theme.c.text_dim }
                    Segmented {
                        options: [0, 3, 10].map(n => ({ value: n, label: n === 0 ? I18n.t("capture.now") : n + " s" }))
                        current: win.delay
                        onChosen: v => win.delay = v
                    }
                }
                Row {                // the keys
                    Layout.alignment: Qt.AlignHCenter
                    spacing: Theme.gapSmall
                    Keycap { text: "←" } Keycap { text: "→" }
                    Note { anchors.verticalCenter: parent.verticalCenter; text: I18n.t("capture.key_what") + "   " }
                    Keycap { text: "Tab" }
                    Note { anchors.verticalCenter: parent.verticalCenter; text: I18n.t("capture.key_kind") + "   " }
                    Keycap { text: "Enter" }
                    Note { anchors.verticalCenter: parent.verticalCenter; text: I18n.t(win.kind === "photo" ? "capture.take" : "capture.record").toLowerCase() + "   " }
                    Keycap { text: "Esc" }
                    Note { anchors.verticalCenter: parent.verticalCenter; text: I18n.t("launcher.key_close") }
                }
            }
        }
    }
}
