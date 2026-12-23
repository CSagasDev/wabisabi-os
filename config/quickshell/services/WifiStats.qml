import QtQuick
import Quickshell
import Quickshell.Io

// Live data of the connected wifi: current speed (↓ ↑), IP and ping. It is NOT a singleton: the wifi panel creates it
// when it opens and it is destroyed when it closes, so it only measures (and only runs processes) while the panel is visible.
Scope {
    id: cx
    property string iface: ""             // the connected wifi, or the cable if there is no wifi, e.g. wlp2s0; "" = none
    property string ip: ""                // IPv4 of that interface
    property real down: -1                // B/s; -1 = not measured yet (a second reading is needed)
    property real up: -1
    property real ping: -2                // ms; -1 = no reply, -2 = not measured yet

    // B/s → short text: B/s, KB/s or MB/s (with a decimal if smaller than 10)
    function readable(bps) {
        if (bps < 0) return "…";
        const u = bps < 1024 ? [bps, "B/s"] : (bps < 1048576 ? [bps / 1024, "KB/s"] : [bps / 1048576, "MB/s"]);
        return (u[0] < 10 && u[1] !== "B/s" ? u[0].toFixed(1) : Math.round(u[0])) + " " + u[1];
    }
    readonly property string pingText: ping === -2 ? "…" : (ping < 0 ? I18n.t("wifi.no_reply") : Math.round(ping) + " ms")

    // interface and IP: every 4 s, in case the network changes with the panel open
    Process {
        id: readIface
        command: ["sh", "-c", "d=$(nmcli -t -f DEVICE,TYPE,STATE device | awk -F: '$3==\"connected\" && $2==\"wifi\" {w=$1} $3==\"connected\" && $2==\"ethernet\" && !e {e=$1} END {print w ? w : e}');"
                  + " echo \"$d\"; [ -n \"$d\" ] && ip -4 -o addr show dev \"$d\" | awk '{print $4}' | cut -d/ -f1 | head -n1"]
        stdout: StdioCollector {
            onStreamFinished: {
                const l = text.split("\n");
                if (cx.iface !== l[0]) { cx.down = -1; cx.up = -1; cx.previous = {} }
                cx.iface = l[0] || "";
                cx.ip = l[1] || "";
            }
        }
    }
    Timer { interval: 4000; running: true; repeat: true; triggeredOnStart: true; onTriggered: readIface.running = true }

    // speed: per-second difference of the kernel counters (they do not signal changes: they are read again every 1 s)
    property var previous: ({})          // { rx: [bytes, ms], tx: [bytes, ms] }
    function rate(which, bytes) {
        const now = Date.now(), p = previous[which];
        const n = Object.assign({}, previous); n[which] = [bytes, now]; previous = n;
        if (!p || now <= p[1] || bytes < p[0]) return -1;
        return (bytes - p[0]) * 1000 / (now - p[1]);
    }
    readonly property string path: iface ? "/sys/class/net/" + iface + "/statistics/" : ""
    FileView {
        id: rx
        path: cx.path ? cx.path + "rx_bytes" : ""
        onLoaded: { const v = cx.rate("rx", parseFloat(text())); if (v >= 0) cx.down = v }
    }
    FileView {
        id: tx
        path: cx.path ? cx.path + "tx_bytes" : ""
        onLoaded: { const v = cx.rate("tx", parseFloat(text())); if (v >= 0) cx.up = v }
    }
    Timer { interval: 1000; running: cx.path !== ""; repeat: true; onTriggered: { rx.reload(); tx.reload() } }

    // ping to 1.1.1.1 every 3 s (waits up to 2 s for the reply)
    Process {
        id: pinger
        command: ["ping", "-n", "-c", "1", "-W", "2", "1.1.1.1"]
        stdout: StdioCollector {
            onStreamFinished: { const m = /time=([0-9.]+)/.exec(text); cx.ping = m ? parseFloat(m[1]) : -1 }
        }
    }
    Timer { interval: 3000; running: cx.iface !== ""; repeat: true; triggeredOnStart: true
            onTriggered: if (!pinger.running) pinger.running = true }
}
