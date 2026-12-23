pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Hyprland

// Screen brightness:
//  · laptop: /sys/class/backlight/*; the file is watched, so any change (keys, brightnessctl, Omarchy's swayosd)
//    signals. On a desktop PC there is none: "present" stays false.
//  · external monitors with DDC/CI (the MSI): ddcutil, over the i2c bus that "ddcutil detect" says. They do not
//    signal by themselves: their level is known when we change it ourselves.
// The brightness keys (scripts/wabi-brightness → IPC "brightness") change the one of the monitor with focus.
// adjusted() tells the indicator; "last" is the level (0–1) of the screen that changed.
Singleton {
    id: brightness

    // ---------- laptop ----------
    property string device: ""          // e.g. amdgpu_bl1
    property int value: -1
    property int max: 0
    readonly property bool present: device !== "" && max > 0
    readonly property real level: present && value >= 0 ? value / max : 0
    readonly property string icon: iconFor(level)
    signal adjusted()                    // only when it really changes, not when first read
    property real last: 0
    readonly property string lastIcon: iconFor(last)
    function iconFor(n) { return n < 0.34 ? "󰃞" : (n < 0.67 ? "󰃟" : "󰃠") }

    readonly property string path: device ? "/sys/class/backlight/" + device + "/" : ""
    Process {
        running: true
        command: ["sh", "-c", "ls /sys/class/backlight 2>/dev/null | head -n1"]
        stdout: StdioCollector { onStreamFinished: brightness.device = text.trim() }
    }
    FileView {
        path: brightness.path ? brightness.path + "max_brightness" : ""
        onLoaded: brightness.max = parseInt(text()) || 0
    }
    FileView {
        path: brightness.path ? brightness.path + "brightness" : ""
        watchChanges: true
        onFileChanged: reload()
        onLoaded: {
            const v = parseInt(text());
            if (isNaN(v) || v === brightness.value) return;
            const before = brightness.value;
            brightness.value = v;
            if (before >= 0) { brightness.last = brightness.level; brightness.adjusted() }
        }
    }

    // ---------- external monitors over DDC/CI ----------
    // { "HDMI-A-1": 4 }: Hyprland monitor → i2c bus. Without ddcutil, or without DDC monitors, it stays empty.
    property var ddc: ({})
    property var ddcLevels: ({})         // last known level of each one (0–1)
    Process {
        id: detect
        running: true
        command: ["sh", "-c", "command -v ddcutil >/dev/null && ddcutil detect --terse 2>/dev/null"]
        stdout: StdioCollector {
            onStreamFinished: {
                const m = {};
                text.split(/\n\s*\n/).forEach(b => {
                    if (!/^Display /m.test(b)) return;                   // "Invalid display" = the laptop's
                    const bus = /i2c-(\d+)/.exec(b), con = /DRM connector:\s+card\d+-(\S+)/.exec(b);
                    if (bus && con) m[con[1]] = parseInt(bus[1]);
                });
                brightness.ddc = m;
            }
        }
    }
    // when a monitor is connected or removed, search again
    Connections {
        target: Quickshell
        function onScreensChanged() { detect.running = false; detect.running = true }
    }

    // raise or lower (step in %, e.g. ±5) the one of the monitor with focus, or the one given
    function change(step, monitor) {
        const m = monitor || (Hyprland.focusedMonitor ? Hyprland.focusedMonitor.name : "");
        if (ddc[m] !== undefined) {
            if (ddcChange.running && m !== ddcMonitor) return;          // another monitor half done: ignored
            ddcMonitor = m;
            ddcPending += step;
            if (!ddcChange.running) runDdc();
        } else {
            // laptop: the watched file tells the indicator by itself
            Quickshell.execDetached(["brightnessctl", "-q", "set", Math.abs(step) + "%" + (step < 0 ? "-" : "+")]);
        }
    }
    // DDC is slow (~0.1–0.3 s per command): the presses that arrive meanwhile are added up and go in the next one
    property string ddcMonitor: ""
    property int ddcPending: 0
    function runDdc() {
        const step = ddcPending, bus = ddc[ddcMonitor];
        ddcPending = 0;
        ddcChange.command = ["sh", "-c", "ddcutil --bus " + bus + " --noverify setvcp 10 " + (step < 0 ? "- " : "+ ") + Math.abs(step)
                             + " && ddcutil --bus " + bus + " getvcp 10 --terse"];
        ddcChange.running = true;
    }
    Process {
        id: ddcChange
        stdout: StdioCollector {
            onStreamFinished: {
                const v = /VCP 10 C (\d+) (\d+)/.exec(text);
                if (!v || parseInt(v[2]) <= 0) return;
                const n = Object.assign({}, brightness.ddcLevels);
                n[brightness.ddcMonitor] = parseInt(v[1]) / parseInt(v[2]);
                brightness.ddcLevels = n;
                brightness.last = n[brightness.ddcMonitor];
                brightness.adjusted();
            }
        }
        onExited: if (brightness.ddcPending !== 0) brightness.runDdc()
    }

    IpcHandler {
        target: "brightness"
        function up(): void { brightness.change(5) }
        function down(): void { brightness.change(-5) }
        // query for tests (changes nothing)
        function status(): string {
            return "laptop " + (brightness.present ? Math.round(brightness.level * 100) + " %" : "no backlight")
                   + " · DDC " + JSON.stringify(brightness.ddc) + " · DDC levels " + JSON.stringify(brightness.ddcLevels);
        }
    }
}
