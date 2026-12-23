import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import Wabi
import qs.components
import qs.lock
import qs.services

// the power screen: the wallpaper blurred over the whole monitor, the seal, the farewell of the time of day, how long
// it has been on, and a button for each way out. ← → choose · Enter (or a click) does it · Esc goes back.
// Leaving the session, restarting and turning off ask once more (the button turns red: Enter again); moving away, or
// four seconds, takes it back. What each one does is in scripts/wabi-powermenu (in the test it only notifies).
PanelWindow {
    id: win
    required property var openScreen
    property bool fromMenu: false
    signal dismissed()
    screen: openScreen
    anchors { top: true; bottom: true; left: true; right: true }
    exclusionMode: ExclusionMode.Ignore
    color: "transparent"
    WlrLayershell.namespace: "wabi-power"
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.keyboardFocus: WlrKeyboardFocus.Exclusive

    readonly property var icons: ({ lock: "󰌾", suspend: "󰒲", logout: "󰍃", reboot: "󰜉", poweroff: "󰐥", hibernate: "󰋊" })
    readonly property var risky: ["logout", "reboot", "poweroff"]
    property var info: ({ greeting: "", uptime: "", ids: ["lock", "suspend", "logout", "reboot", "poweroff"] })
    property int current: info.ids.indexOf("poweroff")
    property string armed: ""                // a risky one, waiting for the second Enter
    Process {
        running: true
        command: [System.script("wabi-powermenu"), "info"]
        stdout: StdioCollector { onStreamFinished: { try { win.info = JSON.parse(text); win.current = win.info.ids.indexOf("poweroff") } catch (e) {} } }
    }
    Timer { id: disarm; interval: 4000; onTriggered: win.armed = "" }

    function move(d) { current = (current + d + info.ids.length) % info.ids.length; armed = "" }
    function choose(i) {
        const id = info.ids[i];
        if (!id) return;
        current = i;
        if (risky.indexOf(id) >= 0 && armed !== id) { armed = id; disarm.restart(); return }
        leave(() => System.run(System.script("wabi-powermenu") + " do " + id));
    }
    function back() {
        if (armed !== "") { armed = ""; return }
        leave(fromMenu ? () => System.run(System.script("wabi-menu") + " '' wabi-powermenu") : null);
    }

    // ---- coming and going: the whole screen fades, the middle rises a little ----
    property bool leaving: false
    function leave(then) {
        if (leaving) return;
        leaving = true; shell.opacity = 0; middle.rise = Theme.gapLarge;
        bye.then = then; bye.restart();
    }
    Timer { id: bye; property var then: null; interval: Theme.timeFade; onTriggered: { win.dismissed(); if (then) then() } }

    Item {
        id: shell
        anchors.fill: parent
        focus: true
        opacity: 0
        Component.onCompleted: { opacity = 1; middle.rise = 0 }
        Behavior on opacity { NumberAnimation { duration: Theme.timeFade; easing.type: Theme.easing } }
        Keys.onPressed: e => {
            if (e.key === Qt.Key_Left || e.key === Qt.Key_Up || e.key === Qt.Key_Backtab) win.move(-1);
            else if (e.key === Qt.Key_Right || e.key === Qt.Key_Down || e.key === Qt.Key_Tab) win.move(1);
            else if (e.key === Qt.Key_Return || e.key === Qt.Key_Enter || e.key === Qt.Key_Space) win.choose(win.current);
            else if (e.key === Qt.Key_Escape) win.back();
            else return;
            e.accepted = true;
        }

        LockBackground { anchors.fill: parent; detail: 0.5 }
        Rectangle { anchors.fill: parent; color: Qt.alpha(Theme.c.surface, 0.25) }
        MouseArea { anchors.fill: parent; onClicked: win.back() }      // a click on the picture goes back

        ColumnLayout {
            id: middle
            property real rise: Theme.gapLarge * 2
            anchors.centerIn: parent
            anchors.verticalCenterOffset: rise
            Behavior on rise { NumberAnimation { duration: Theme.timeFade; easing.type: Theme.easing } }
            spacing: Theme.gapLarge

            Seal { Layout.alignment: Qt.AlignHCenter; size: Theme.sealSize * 1.5 }
            Label {
                Layout.alignment: Qt.AlignHCenter
                text: win.info.greeting; strong: true
                font.pixelSize: Theme.fontDisplay * 1.6
            }
            Note {
                Layout.alignment: Qt.AlignHCenter
                visible: win.info.uptime !== ""
                text: I18n.t("powermenu.uptime", win.info.uptime)
            }

            // ---- a button for each way out ----
            Row {
                Layout.alignment: Qt.AlignHCenter; Layout.topMargin: Theme.gapLarge * 2
                spacing: Theme.gapLarge
                Repeater {
                    model: win.info.ids
                    Item {
                        id: tile
                        required property string modelData
                        required property int index
                        readonly property bool on: win.current === index
                        readonly property bool armed: win.armed === modelData
                        readonly property color tint: armed ? Theme.fixedRed : Theme.c.primary
                        width: Theme.sealSize * 2.5; height: width + Theme.gapLarge * 2
                        // they come one after the other
                        opacity: 0
                        transform: Translate { id: drop; y: Theme.gapLarge }
                        Component.onCompleted: arrive.start()
                        SequentialAnimation {
                            id: arrive
                            PauseAnimation { duration: Theme.timeSwitch + tile.index * 40 }
                            ParallelAnimation {
                                NumberAnimation { target: tile; property: "opacity"; to: 1; duration: Theme.timeFade; easing.type: Theme.easing }
                                NumberAnimation { target: drop; property: "y"; to: 0; duration: Theme.timeFade; easing.type: Theme.easing }
                            }
                        }
                        Rectangle {
                            id: box
                            width: parent.width; height: width
                            radius: Theme.radiusCard
                            color: tile.on ? Qt.alpha(tile.tint, 0.22) : Qt.alpha(Theme.c.surface, 0.55)
                            border.width: tile.on ? Theme.ringWidth : Theme.borderWidth
                            border.color: tile.on ? tile.tint : Theme.lineIsland
                            scale: tile.on ? 1.06 : 1
                            Behavior on color { ColorAnimation { duration: Theme.timeSwitch } }
                            Behavior on border.color { ColorAnimation { duration: Theme.timeSwitch } }
                            Behavior on scale { NumberAnimation { duration: Theme.timeSwitch; easing.type: Theme.easing } }
                            Label {
                                anchors.centerIn: parent
                                text: win.icons[tile.modelData] || "󰐥"
                                font.family: Theme.iconFont; font.pixelSize: Theme.iconSizeBig * 2.5
                                color: tile.on ? tile.tint : Theme.c.text
                                Behavior on color { ColorAnimation { duration: Theme.timeSwitch } }
                            }
                            Smile { visible: tile.on; radius: Theme.radiusCard }
                        }
                        Label {
                            anchors { top: box.bottom; topMargin: Theme.gapMedium; horizontalCenter: parent.horizontalCenter }
                            text: tile.armed ? I18n.t("powermenu.confirm", I18n.t("powermenu." + tile.modelData)) : I18n.t("powermenu." + tile.modelData)
                            color: tile.armed ? Theme.fixedRed : tile.on ? Theme.c.primary : Theme.c.text_dim
                            strong: tile.on
                        }
                        MouseArea {
                            anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                            onEntered: if (win.current !== tile.index) { win.current = tile.index; win.armed = "" }
                            onClicked: win.choose(tile.index)
                        }
                    }
                }
            }

            // ---- the keys, drawn as keys ----
            Row {
                Layout.alignment: Qt.AlignHCenter; Layout.topMargin: Theme.gapLarge * 2
                spacing: Theme.gapSmall
                Keycap { text: "←" } Keycap { text: "→" }
                Note { anchors.verticalCenter: parent.verticalCenter; text: I18n.t("launcher.key_choose") + "   " }
                Keycap { text: "Enter" }
                Note { anchors.verticalCenter: parent.verticalCenter
                       text: (win.armed !== "" ? I18n.t("powermenu.key_again") : I18n.t("powermenu.key_do")) + "   " }
                Keycap { text: "Esc" }
                Note { anchors.verticalCenter: parent.verticalCenter; text: I18n.t(win.fromMenu ? "launcher.key_back" : "launcher.key_close") }
            }
        }
    }
}
