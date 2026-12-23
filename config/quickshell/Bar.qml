import QtQuick
import Wabi
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import Quickshell.Widgets
import Quickshell.Hyprland
import Quickshell.Services.SystemTray
import qs.components
import qs.panels
import qs.services

// the bar of one monitor, in ISLANDS (like Lucid, with Wabi's own touch): left CL + workspaces and the song, center
// the clock, right tray and status. Each island is a translucent pill; its pieces light up and smile under the mouse. Each bubble opens its panel; panels are built ON OPEN (LazyLoader) and
// freed on close.
PanelWindow {
    id: bar
    required property var modelData
    screen: modelData
    // top or bottom of the screen, flush or floating away from the edge (Theme: bar.position and bar.floating)
    anchors { top: !Theme.barAtBottom; bottom: Theme.barAtBottom; left: true; right: true }
    margins { top: Theme.barAtBottom ? 0 : Theme.barFloatGap; bottom: Theme.barAtBottom ? Theme.barFloatGap : 0 }
    implicitHeight: Theme.barHeight
    exclusiveZone: Theme.barHeight
    color: "transparent"
    WlrLayershell.namespace: "wabi-qs"
    readonly property var monitor: Hyprland.monitorFor(modelData)

    // one panel open at a time; a click on its bubble closes it (without reopening it on release: the click outside
    // already closed it an instant before)
    property string panel: ""
    property string lastClosed: ""
    property real closedAt: 0
    function toggle(n) {
        if (n === lastClosed && Date.now() - closedAt < 300) return;
        panel = panel === n ? "" : n;
    }
    function closePanel() { lastClosed = panel; closedAt = Date.now(); panel = "" }
    // when a panel closes, collect the JS garbage it left (otherwise the engine keeps it until it needs the memory)
    onPanelChanged: if (panel === "") collect.restart()
    Timer { id: collect; interval: 1000; onTriggered: gc() }

    // menu of a tray icon: a single "tray" panel that shows the menu of the chosen icon
    property var trayMenuItem: null
    property Item trayMenuAnchor: null
    function openTrayMenu(item, anchor) {
        const same = item === trayMenuItem;
        if (panel === "tray" && same) { closePanel(); return }
        if (panel === "" && same && lastClosed === "tray" && Date.now() - closedAt < 300) return;   // the click that closed it
        trayMenuItem = item; trayMenuAnchor = anchor;
        panel = "";                  // if the one of another icon was open, it is built again with this one's menu
        panel = "tray";
    }

    // panel actions through scripts (wifi, Bluetooth); their answer stays in "message" for the open panel
    property string message: ""
    Process {
        id: action
        stdout: SplitParser { onRead: l => bar.message = l }
    }
    function run(args) { action.running = false; action.command = args; action.running = true }

    // to test from the terminal:  qs -p config/quickshell/shell.qml ipc call bar-HDMI-A-1 open audio
    IpcHandler {
        target: "bar-" + bar.modelData.name
        function open(n: string): void { bar.panel = n }
        function close(): void { bar.panel = "" }
        // queries for tests (they open nothing): tray icons and the state of the Claude logo
        function tray(): string {
            const r = [];
            for (let i = 0; i < trayRepeater.count; i++) {
                const b = trayRepeater.itemAt(i), e = b.modelData;
                r.push(i + ":" + (e.id || e.title) + (e.hasMenu ? " (menu)" : "") + (e.onlyMenu ? " (menu only)" : "") + (b.image ? "" : " NO-IMAGE"));
            }
            return r.join(" · ");
        }
        function claude(): string {
            return (claudeBubble.visible ? "" : "hidden · ") + "image " + (claudeBubble.image.split("/").pop() || "generic") + " · ring " + claudeBubble.ring + " " + claudeBubble.ringColor
                   + " · session " + Claude.usage.session.pct + " % (" + Claude.sessionLevel + ") · week " + Claude.usage.week.pct
                   + " % (" + Claude.weekLevel + ") · tooltip «" + Claude.summary + "»";
        }
        // menu of tray icon N (0 = the first), like the right click
        function menu(n: int): void { const b = trayRepeater.itemAt(n); if (b) bar.openTrayMenu(b.modelData, b) }
        // state of the workspaces in this bar, read from its bubbles (for tests): "1:here,dot 2:dim …"
        function workspaces(): string {
            const r = [];
            for (let i = 0; i < wsRepeater.count; i++) {
                const b = wsRepeater.itemAt(i);
                const e = [b.active ? "here" : "", b.ring ? "ring" : "", b.dot ? "dot" : "", b.dim ? "dim" : ""].filter(x => x);
                r.push(b.num + ":" + (e.join(",") || "-"));
            }
            return r.join(" ");
        }
    }

    // ---- left: CL + workspaces, and the song when something is playing ----
    RowLayout {
        id: leftRow
        anchors { left: parent.left; leftMargin: Theme.islandEdge; verticalCenter: parent.verticalCenter }
        spacing: Theme.gap
        Island {
            id: wsIsland
            cascade: 0
            // Wabi's seal: 侘 (wabi), in the primary; it opens the menu
            Item {
                id: sealBubble
                implicitWidth: sealRow.implicitWidth + Theme.controlMarginSmall * 2
                implicitHeight: Theme.bubble
                Row {
                    id: sealRow
                    anchors.centerIn: parent
                    spacing: Theme.gapTiny
                    Text { text: "侘"; color: Theme.c.primary; font.family: Theme.sealFont; font.pixelSize: Theme.fontTitle; font.bold: true; renderType: Text.NativeRendering }
                }
                Smile { visible: sealArea.containsMouse }
                MouseArea { id: sealArea; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: System.run(System.script("wabi-menu")) }
            }
            // filled = where you are · ring = seen on another monitor (same in every bar) ·
            // dot = has windows · dim = empty and not seen. Marks without a number, or the numbered bubbles
            // (Theme.wsNumbers, "bar.workspaceNumbers" in the theme)
            Row {
            spacing: Theme.wsNumbers ? Theme.gap : Theme.wsSpacing
            Repeater {
                id: wsRepeater
                model: Workspaces.numbersFor(bar.monitor)
                Item {
                    id: ws
                    required property int modelData
                    readonly property int num: modelData
                    readonly property var st: Workspaces.stateOf(num, bar.monitor)
                    readonly property bool active: st.here
                    readonly property bool ring: st.shown
                    readonly property bool dot: st.windows
                    readonly property bool dim: !st.here && !st.shown && !st.windows
                    function go() { System.run("hyprctl dispatch 'hl.dsp.focus({ workspace = " + num + " })'") }
                    implicitWidth: Theme.wsNumbers ? numbered.implicitWidth : mark.implicitWidth
                    implicitHeight: Theme.bubble
                    WorkspaceMark {
                        id: mark; visible: !Theme.wsNumbers; anchors.fill: parent
                        num: ws.num; active: ws.active; ring: ws.ring; dot: ws.dot; dim: ws.dim
                        onClicked: ws.go()
                    }
                    Bubble {
                        id: numbered; visible: Theme.wsNumbers; anchors.fill: parent; background: false
                        text: ws.num; family: Theme.fontFamily; size: Theme.fontText; bold: true; dotSlot: true   // 12: digit 10 high, even in the 24 circle
                        active: ws.active; ring: ws.ring; dot: ws.dot; dim: ws.dim
                        onClicked: ws.go()
                    }
                }
            }
            }
        }
        // the song: only while a player has one; a click opens its panel (cover, time, buttons), the button plays or pauses
        Island {
            id: songIsland
            cascade: Theme.timeFade / 2
            visible: Audio.player !== null && Audio.player.trackTitle !== ""
            // room for the title: up to the clock island (with a gap), minus the icon, the button and the island's insides;
            // a long title is cut with "…" and, if there is no room at all, only the icon and the button stay
            readonly property real room: clockIsland.x - Theme.gap - (leftRow.x + wsIsland.width + Theme.gap)
                                         - songIcon.width - songButton.width - Theme.islandSpacing * 2 - Theme.islandPadding * 2
            Label { id: songIcon; text: "󰎆"; color: Theme.c.primary; font.family: Theme.iconFont; font.pixelSize: Theme.iconSize }
            Label {
                id: song
                readonly property string now: Audio.player ? [Audio.player.trackTitle, Audio.player.trackArtist].filter(x => x).join(" · ") : ""
                text: now
                // another song: the old title fades, the new one comes in from the right
                property real nudge: 0
                transform: Translate { x: song.nudge }
                onNowChanged: change.restart()
                SequentialAnimation {
                    id: change
                    NumberAnimation { target: song; property: "opacity"; to: 0; duration: Theme.timeSwitch }
                    ScriptAction { script: { song.text = song.now; song.nudge = Theme.gapLarge } }
                    ParallelAnimation {
                        NumberAnimation { target: song; property: "opacity"; to: 1; duration: Theme.timeFade; easing.type: Theme.easing }
                        NumberAnimation { target: song; property: "nudge"; to: 0; duration: Theme.timeFade; easing.type: Theme.easing }
                    }
                }
                visible: songIsland.room >= Theme.mediaMinWidth
                elide: Text.ElideRight; Layout.maximumWidth: Math.min(Theme.mediaMaxWidth, songIsland.room)
                color: songArea.containsMouse ? Theme.c.primary : Theme.c.text
                Smile { visible: songArea.containsMouse }
                MouseArea { id: songArea; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: bar.toggle("music") }
            }
            Bubble {
                id: songButton
                text: Audio.player && Audio.player.isPlaying ? "󰏤" : "󰐊"; background: false
                onClicked: if (Audio.player) Audio.player.togglePlaying()
            }
        }
    }

    // ---- center: clock ----
    Island {
        id: clockIsland
        cascade: Theme.timeFade
        anchors { horizontalCenter: parent.horizontalCenter; verticalCenter: parent.verticalCenter }
        // the time in bold and the date dimmer; with the mouse, both in the primary and the smile under them
        Item {
            id: clockBubble
            implicitWidth: clockRow.implicitWidth + Theme.controlMargin * 2
            implicitHeight: Theme.bubble
            Row {
                id: clockRow
                anchors.centerIn: parent
                spacing: Theme.gapMedium
                Label { text: Clock.time; strong: true; color: clockArea.containsMouse ? Theme.c.primary : Theme.c.text }
                Label { text: Clock.date; color: clockArea.containsMouse ? Theme.c.primary : Theme.c.text_dim }
            }
            Smile { visible: clockArea.containsMouse }
            MouseArea { id: clockArea; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: bar.toggle("calendar") }
        }
    }

    // ---- right: tray (its own island, only if there are icons) and status ----
    RowLayout {
        anchors { right: parent.right; rightMargin: Theme.islandEdge; verticalCenter: parent.verticalCenter }
        spacing: Theme.gap
        // a video being recorded: a red dot that breathes and the time; a click (or Print) stops it
        Island {
            visible: Recording.active
            cascade: 0
            Item {
                implicitWidth: recRow.implicitWidth + Theme.controlMargin * 2
                implicitHeight: Theme.bubble
                Row {
                    id: recRow
                    anchors.centerIn: parent
                    spacing: Theme.gapMedium
                    Rectangle {
                        anchors.verticalCenter: parent.verticalCenter
                        width: Theme.gapMedium + Theme.gapSmall; height: width; radius: width / 2
                        color: Theme.fixedRed
                        SequentialAnimation on opacity {
                            running: Recording.active; loops: Animation.Infinite
                            NumberAnimation { to: 0.3; duration: 700; easing.type: Easing.InOutSine }
                            NumberAnimation { to: 1; duration: 700; easing.type: Easing.InOutSine }
                        }
                    }
                    Label { text: Recording.elapsed; strong: true; color: recArea.containsMouse ? Theme.fixedRed : Theme.c.text }
                }
                Smile { visible: recArea.containsMouse }
                MouseArea { id: recArea; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                            onClicked: System.run(System.script("wabi-record") + " stop") }
            }
        }
        // tray: in the order the apps were opened. Click = open the app (or its menu, if it only has a menu),
        // right click = its menu, middle click and wheel = whatever the app does with them
        Island {
            visible: trayRepeater.count > 0
            cascade: Theme.timeFade * 3 / 2
            Repeater {
                id: trayRepeater
                model: SystemTray.items
                Bubble {
                    id: trayBubble
                    required property var modelData
                    image: modelData.icon; background: false
                    otherClicks: true
                    onClicked: modelData.onlyMenu && modelData.hasMenu ? bar.openTrayMenu(modelData, trayBubble) : modelData.activate()
                    onRightClicked: if (modelData.hasMenu) bar.openTrayMenu(modelData, trayBubble)
                    onMiddleClicked: modelData.secondaryActivate()
                    onWheeled: (delta, horizontal) => modelData.scroll(delta, horizontal)
                }
            }
        }
        Island {
            cascade: Theme.timeFade * 2
            // the mockup's order: notifications, a line, network, Bluetooth, sound, battery, Claude and power
            Bubble {
                id: notificationsBubble
                text: Notifications.dnd ? "󰂛" : (Notifications.unread > 0 ? "󰂞" : "󰂚"); background: false
                tint: Notifications.dnd ? Qt.alpha(Theme.c.text_dim, 0.6) : (Notifications.unread > 0 ? Theme.c.primary : Theme.c.text)
                onClicked: bar.toggle("notifications")
            }
            Rectangle { implicitWidth: Theme.borderWidth; implicitHeight: Theme.iconSize + Theme.gapSmall * 2; color: Theme.lineIsland }   // notifications apart
            Bubble { id: wifiBubble; text: Network.icon; background: false; onClicked: bar.toggle("wifi") }
            Bubble { id: btBubble; visible: Bt.present; text: !Bt.enabled ? "󰂲" : (Bt.connected ? "󰂱" : "󰂯"); background: false; onClicked: bar.toggle("bluetooth") }
            Bubble { id: audioBubble; text: Audio.icon; background: false; onClicked: bar.toggle("audio") }
            Bubble {
                id: batteryBubble
                // a computer without a battery: how it is doing (its power mode; red when it gets too hot)
                text: Battery.present ? Battery.icon : Performance.icon; background: false
                tint: (Battery.present ? !Battery.plugged && Battery.percent <= 15 : Performance.hot) ? Theme.fixedRed : Theme.c.text
                onClicked: bar.toggle(Battery.present ? "battery" : "performance")
            }
            // the agent (today Claude Code): only when one is installed. A generic robot, colored by SESSION usage (normal, amber,
            // red), or the user's own picture (Personalize ▸ Bar; ~/.config/wabi/agent.svg or .png: Wabi brings no company's logo).
            // The ring is the WEEK's; with the mouse over, in the primary and, after a while, a tooltip with the %
            Bubble {
                id: claudeBubble
                visible: Claude.installed
                background: false
                text: "\u{F1719}"
                tint: Claude.sessionLevel === "normal" ? Theme.c.text : Claude.colorFor(Claude.sessionLevel)
                image: Theme.agentLogo && Claude.ownImage !== "" ? "file://" + Claude.ownImage : ""
                ring: Claude.weekLevel !== "normal"
                ringColor: Claude.colorFor(Claude.weekLevel)
                onClicked: bar.toggle("agents")
                onHoveredChanged: if (hovered) tooltipDelay.restart(); else { tooltipDelay.stop(); bar.claudeTooltip = false }
            }
            Bubble { text: "⏻"; tint: Theme.fixedRed; background: false; onClicked: System.run(System.script("wabi-powermenu")) }
        }
    }

    // agent tooltip: shows if the mouse stays over it for half a second and no panel is open
    property bool claudeTooltip: false
    Timer { id: tooltipDelay; interval: Theme.timeTooltipDelay; onTriggered: bar.claudeTooltip = claudeBubble.hovered }
    LazyLoader {
        active: bar.claudeTooltip && bar.panel === ""
        Tooltip { host: bar; anchorItem: claudeBubble; text: Claude.summary }
    }

    // ---- panels: each one hanging from its bubble ----
    LazyLoader {
        active: bar.panel === "calendar"
        PanelCalendar { host: bar; anchorItem: clockBubble; onDismissed: bar.closePanel() }
    }
    LazyLoader {
        active: bar.panel === "audio"
        PanelAudio { host: bar; anchorItem: audioBubble; onDismissed: bar.closePanel() }
    }
    LazyLoader {
        active: bar.panel === "music"
        PanelMusic { host: bar; anchorItem: songIsland; onDismissed: bar.closePanel() }
    }
    LazyLoader {
        active: bar.panel === "bluetooth"
        PanelBluetooth { host: bar; anchorItem: btBubble; onDismissed: bar.closePanel() }
    }
    LazyLoader {
        active: bar.panel === "wifi"
        PanelWifi { host: bar; anchorItem: wifiBubble; onDismissed: bar.closePanel() }
    }
    LazyLoader {
        active: bar.panel === "battery"
        PanelBattery { host: bar; anchorItem: batteryBubble; onDismissed: bar.closePanel() }
    }
    LazyLoader {
        active: bar.panel === "performance"
        PanelPerformance { host: bar; anchorItem: batteryBubble; onDismissed: bar.closePanel() }
    }
    LazyLoader {
        active: bar.panel === "agents"
        PanelAgents { host: bar; anchorItem: claudeBubble; onDismissed: bar.closePanel() }
    }
    LazyLoader {
        active: bar.panel === "tray" && !!bar.trayMenuItem && !!bar.trayMenuAnchor
        PanelTrayMenu { host: bar; anchorItem: bar.trayMenuAnchor; trayItem: bar.trayMenuItem; onDismissed: bar.closePanel() }
    }
    LazyLoader {
        active: bar.panel === "notifications"
        PanelNotifications { host: bar; anchorItem: notificationsBubble; onDismissed: bar.closePanel() }
    }
}
