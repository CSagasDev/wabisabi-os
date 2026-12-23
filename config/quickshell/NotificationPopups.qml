import QtQuick
import Wabi
import Quickshell
import Quickshell.Wayland
import Quickshell.Hyprland
import qs.components
import qs.services

// notification popups: top right of the monitor with focus; each one goes away by itself after 5 s
// (with Do Not Disturb they do not show: they stay only in the panel). When leaving they fade (200 ms) instead of being cut:
// that is why the view carries its own list, where the one leaving Notifications.popups stays until it fades out.
PanelWindow {
    id: pop
    screen: Quickshell.screens.find(x => Hyprland.focusedMonitor && x.name === Hyprland.focusedMonitor.name) || Quickshell.screens[0]
    anchors { top: true; right: true }
    margins { top: Theme.gap; right: Theme.screenMargin }
    exclusiveZone: 0
    implicitWidth: Theme.cardWidth; implicitHeight: Math.max(2, Math.ceil(stack.implicitHeight / 2) * 2)
    color: "transparent"
    visible: view.count > 0
    WlrLayershell.namespace: "wabi-notifications"
    WlrLayershell.layer: WlrLayer.Overlay

    ListModel { id: view }            // { nid, leaving }
    function position(id) { for (let i = 0; i < view.count; i++) if (view.get(i).nid === id) return i; return -1 }
    function sync() {
        const ids = Notifications.popups;
        for (let i = 0; i < view.count; i++) {
            const e = view.get(i);
            if (!e.leaving && ids.indexOf(e.nid) < 0) view.setProperty(i, "leaving", true);
        }
        for (let j = ids.length - 1; j >= 0; j--) {
            const k = position(ids[j]);
            if (k < 0) view.insert(0, { nid: ids[j], leaving: false });
            else if (view.get(k).leaving) view.setProperty(k, "leaving", false);   // it came back (the app renewed it)
        }
    }
    Connections { target: Notifications; function onPopupsChanged() { pop.sync() } }
    Component.onCompleted: sync()

    Column {
        id: stack; width: parent.width; spacing: Theme.gapMedium
        Repeater {
            model: view
            Card {
                id: card
                cascade: 0                    // it slides in from the right
                required property int nid
                required property bool leaving
                // when deleted, Notifications no longer has it: the last thing is kept showing while it fades
                readonly property var live: Notifications.find(nid) || null
                property var last: ({ id: nid, app: "", title: "", body: "", time: 0, read: true })
                onLiveChanged: if (live) last = live
                Component.onCompleted: if (live) last = live
                notif: live || last
                popup: true
                enabled: !leaving
                opacity: leaving ? 0 : 1
                Behavior on opacity { NumberAnimation { duration: Theme.timeFade } }
                // 5 s from when it arrived or from when the app renewed it (its time changes)
                readonly property real time: live ? live.time : 0
                onTimeChanged: if (live && !leaving) countdown.restart()
                Timer { id: countdown; running: !card.leaving; interval: Theme.timePopup; onTriggered: Notifications.expire(card.nid) }
                Timer {
                    running: card.leaving; interval: Theme.timeFade + 20
                    onTriggered: { const k = pop.position(card.nid); if (k >= 0 && view.get(k).leaving) view.remove(k) }
                }
            }
        }
    }
}
