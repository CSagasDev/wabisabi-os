pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io

// How the computer is doing: processor, memory, temperature and power mode (scripts/wabi-performance). It is what a computer
// without a battery shows in the battery's place: read every 30 s for the bar's icon, and every 2 s with its panel open
// (watching). With a battery nothing is read.
Singleton {
    id: perf
    property bool watching: false
    property var info: ({ memUsed: 0, memTotal: 0, temp: null, profile: "", profiles: [] })
    property real cpu: 0                 // 0–1, between the last two readings
    property real lastBusy: 0
    property real lastTotal: 0
    readonly property bool hot: info.temp !== null && info.temp >= 95      // many processors work at 80–90 by design
    readonly property string icon: ({ "power-saver": "󰌪", "balanced": "󰾅" })[info.profile] || "󰓅"

    function refresh() { reader.running = true }
    Process {
        id: reader
        command: [System.script("wabi-performance")]
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    const n = JSON.parse(text);
                    if (perf.lastTotal > 0 && n.cpuTotal > perf.lastTotal)
                        perf.cpu = Math.max(0, Math.min(1, (n.cpuBusy - perf.lastBusy) / (n.cpuTotal - perf.lastTotal)));
                    perf.lastBusy = n.cpuBusy; perf.lastTotal = n.cpuTotal;
                    perf.info = n;
                } catch (e) {}
            }
        }
    }
    Timer {
        interval: perf.watching ? 2000 : 30000
        running: perf.watching || !Battery.present
        repeat: true; triggeredOnStart: true
        onTriggered: perf.refresh()
    }
}
