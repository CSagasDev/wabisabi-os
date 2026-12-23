pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io

// a video being recorded (scripts/wabi-record): the bar shows a red dot and the time while it lasts.
// The script says when it starts and stops (IPC "recording"); on start the desktop also asks, in case one was already
// running, and every few seconds checks it did not end by itself.
Singleton {
    id: rec
    property bool active: false
    property int since: 0                    // when it started (seconds since 1970)
    property int now: 0
    readonly property string elapsed: {
        const s = Math.max(0, now - since);
        return Math.floor(s / 60) + ":" + String(s % 60).padStart(2, "0");
    }
    function check() { ask.running = true }
    Process {
        id: ask
        running: true
        command: [System.script("wabi-record"), "status"]
        stdout: StdioCollector { onStreamFinished: {
            const f = text.trim().split("\t");
            rec.active = f.length >= 3;
            if (rec.active) { rec.since = Number(f[2]); rec.now = Math.floor(Date.now() / 1000) }
        } }
    }
    Timer { interval: 1000; repeat: true; running: rec.active; onTriggered: rec.now = Math.floor(Date.now() / 1000) }
    Timer { interval: 5000; repeat: true; running: rec.active; onTriggered: rec.check() }
    IpcHandler {
        target: "recording"
        function started(): void { rec.check() }
        function stopped(): void { rec.active = false }
        function isActive(): bool { return rec.active }       // for tests
    }
}
