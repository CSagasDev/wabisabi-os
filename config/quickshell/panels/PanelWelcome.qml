import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import Wabi
import qs.components
import qs.lock
import qs.services

// the welcome: the wallpaper blurred over the whole monitor, the seal, the greeting, a square for each first step
// (wallpaper, colors, network, shortcuts: each opens its place) and the three shortcuts to know, read from
// config/wabi/shortcuts.tsv (so they follow if they are changed). ← → choose · Enter opens · Esc (or Start) closes.
PanelWindow {
    id: win
    required property var openScreen
    signal dismissed()
    signal stepChosen(int index, string command)        // Welcome.qml hides it while that step is open, then brings it back
    screen: openScreen
    anchors { top: true; bottom: true; left: true; right: true }
    exclusionMode: ExclusionMode.Ignore
    color: "transparent"
    WlrLayershell.namespace: "wabi-welcome"
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.keyboardFocus: WlrKeyboardFocus.Exclusive

    readonly property var steps: [
        { icon: "󰸉", label: "welcome.step_wallpaper", run: "wabi-wallpapers" },
        { icon: "󰏘", label: "welcome.step_colors", run: "wabi-hub theme" },
        { icon: "󰖩", label: "welcome.step_network", run: "wabi-hub network" },
        { icon: "󰌌", label: "welcome.step_shortcuts", run: "wabi-hub keyboard" }
    ]
    property int current: -1                 // -1 nothing yet · 0…3 a step · 4 Start

    // the three shortcuts to know, as they are now in shortcuts.tsv
    readonly property var know: ["shortcut.launcher", "shortcut.menu", "shortcut.sheet"]
    property var knowKeys: ({})              // { "shortcut.menu": ["Super", "M"], … }
    FileView {
        path: System.config + "/shortcuts.tsv"
        onLoaded: {
            const names = { MOD: "Super", SHIFT: "Shift", CTRL: "Ctrl", ALT: "Alt", SPACE: I18n.t("hub.keyboard.space"), RETURN: "Enter" };
            const out = {};
            for (const line of text().split("\n")) {
                const f = line.split("|").map(x => x.trim());
                if (f.length < 2 || win.know.indexOf(f[1]) < 0) continue;
                out[f[1]] = f[0].split("+").map(k => k.trim()).filter(k => k).map(k => names[k.toUpperCase()] || k);
            }
            win.knowKeys = out;
        }
    }

    function move(d) {
        if (current < 0) { current = d > 0 ? 0 : steps.length; return }      // the first arrow starts at an edge
        current = (current + d + steps.length + 1) % (steps.length + 1);
    }
    function choose(i) {
        if (i >= steps.length) { leave(null); return }
        const cmd = System.script(steps[i].run.split(" ")[0]) + steps[i].run.slice(steps[i].run.split(" ")[0].length);
        win.stepChosen(i, cmd);
    }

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
        Behavior on opacity { NumberAnimation { duration: Theme.timeFade * 2; easing.type: Theme.easing } }
        Keys.onPressed: e => {
            if (e.key === Qt.Key_Left || e.key === Qt.Key_Up || e.key === Qt.Key_Backtab) win.move(-1);
            else if (e.key === Qt.Key_Right || e.key === Qt.Key_Down || e.key === Qt.Key_Tab) win.move(1);
            else if (e.key === Qt.Key_Return || e.key === Qt.Key_Enter || e.key === Qt.Key_Space) { if (win.current >= 0) win.choose(win.current) }
            else if (e.key === Qt.Key_Escape) win.leave(null);
            else return;
            e.accepted = true;
        }

        LockBackground { anchors.fill: parent; detail: 0.5 }
        Rectangle { anchors.fill: parent; color: Qt.alpha(Theme.c.surface, 0.25) }

        ColumnLayout {
            id: middle
            property real rise: Theme.gapLarge * 2
            anchors.centerIn: parent
            anchors.verticalCenterOffset: rise
            Behavior on rise { NumberAnimation { duration: Theme.timeFade * 2; easing.type: Theme.easing } }
            spacing: Theme.gapLarge

            Seal { Layout.alignment: Qt.AlignHCenter; size: Theme.sealSize * 1.5 }
            Label {
                Layout.alignment: Qt.AlignHCenter
                text: I18n.t("welcome.title", Quickshell.env("USER") || ""); strong: true
                font.pixelSize: Theme.fontDisplay * 1.6
            }
            Note { Layout.alignment: Qt.AlignHCenter; text: I18n.t("welcome.text") }
            Note { Layout.alignment: Qt.AlignHCenter; text: I18n.t("welcome.meaning"); color: Theme.c.primary }

            // ---- the first steps ----
            Row {
                Layout.alignment: Qt.AlignHCenter; Layout.topMargin: Theme.gapLarge * 2
                spacing: Theme.gapLarge
                Repeater {
                    model: win.steps
                    Item {
                        id: tile
                        required property var modelData
                        required property int index
                        readonly property bool on: win.current === index
                        width: Theme.sealSize * 2.5; height: width + Theme.gapLarge * 2
                        opacity: 0
                        transform: Translate { id: drop; y: Theme.gapLarge }
                        Component.onCompleted: arrive.start()
                        SequentialAnimation {
                            id: arrive
                            PauseAnimation { duration: Theme.timeFade + tile.index * 60 }
                            ParallelAnimation {
                                NumberAnimation { target: tile; property: "opacity"; to: 1; duration: Theme.timeFade; easing.type: Theme.easing }
                                NumberAnimation { target: drop; property: "y"; to: 0; duration: Theme.timeFade; easing.type: Theme.easing }
                            }
                        }
                        Rectangle {
                            id: box
                            width: parent.width; height: width
                            radius: Theme.radiusCard
                            color: tile.on ? Qt.alpha(Theme.c.primary, 0.22) : Qt.alpha(Theme.c.surface, 0.55)
                            border.width: tile.on ? Theme.ringWidth : Theme.borderWidth
                            border.color: tile.on ? Theme.c.primary : Theme.lineIsland
                            scale: tile.on ? 1.06 : 1
                            Behavior on color { ColorAnimation { duration: Theme.timeSwitch } }
                            Behavior on scale { NumberAnimation { duration: Theme.timeSwitch; easing.type: Theme.easing } }
                            Label {
                                anchors.centerIn: parent
                                text: tile.modelData.icon
                                font.family: Theme.iconFont; font.pixelSize: Theme.iconSizeBig * 2.5
                                color: tile.on ? Theme.c.primary : Theme.c.text
                                Behavior on color { ColorAnimation { duration: Theme.timeSwitch } }
                            }
                            Smile { visible: tile.on; radius: Theme.radiusCard }
                        }
                        Label {
                            anchors { top: box.bottom; topMargin: Theme.gapMedium; horizontalCenter: parent.horizontalCenter }
                            text: I18n.t(tile.modelData.label)
                            color: tile.on ? Theme.c.primary : Theme.c.text_dim
                            strong: tile.on
                        }
                        MouseArea {
                            anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                            // only a mouse that moves chooses (one resting there while it opens does not)
                            onPositionChanged: if (win.current !== tile.index) win.current = tile.index
                            onClicked: win.choose(tile.index)
                        }
                    }
                }
            }

            // ---- the three shortcuts to know ----
            Row {
                Layout.alignment: Qt.AlignHCenter; Layout.topMargin: Theme.gapLarge
                spacing: Theme.gapSmall
                Repeater {
                    model: win.know
                    Row {
                        required property string modelData
                        required property int index
                        spacing: Theme.gapSmall
                        Repeater { model: win.knowKeys[parent.modelData] || []; Keycap { required property string modelData; text: modelData } }
                        Note { anchors.verticalCenter: parent.verticalCenter; text: I18n.t("welcome.know_" + parent.modelData.split(".")[1]) + (parent.index < 2 ? "   ·   " : "") }
                    }
                }
            }

            // ---- start ----
            Button {
                Layout.alignment: Qt.AlignHCenter; Layout.topMargin: Theme.gapLarge
                text: I18n.t("welcome.start")
                active: win.current === win.steps.length
                fontSize: Theme.fontSub
                onClicked: win.leave(null)
                onHoveredChanged: if (hovered) win.current = win.steps.length
            }
        }
    }
}
