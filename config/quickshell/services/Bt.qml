pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Bluetooth

// Bluetooth: READ natively; actions (turn on, connect, pair…) go through scripts/wabi-bt,
// which in the test only announce.
Singleton {
    id: bt
    readonly property var adapter: Bluetooth.defaultAdapter
    readonly property bool present: !!adapter            // a desktop computer may not have it: then the bar does not show it
    readonly property bool enabled: adapter ? adapter.enabled : false
    readonly property var devices: adapter ? adapter.devices.values : []
    readonly property bool connected: devices.some(d => d.connected)

    function iconFor(i) {
        if (!i) return "󰂯";
        if (i.indexOf("audio-head") === 0) return "󰋋";
        if (i.indexOf("audio") === 0) return "󰓃";
        if (i.indexOf("input-keyboard") === 0) return "󰌌";
        if (i.indexOf("input-mouse") === 0) return "󰍽";
        if (i.indexOf("input-gaming") === 0) return "󰊴";
        if (i.indexOf("phone") === 0) return "󰏲";
        return "󰂯";
    }
}
