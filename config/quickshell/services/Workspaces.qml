pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Hyprland
import Quickshell.Io

// Bar workspaces: how many are shown, which ones go in each bar and the state of each one.
// Each bar shows the ones of its monitor (where Hyprland has them; one that does not exist yet, where it is saved in
// config/wabi/displays.tsv, the 5th field "1-3, 5"); with a single monitor, all of them.
// The total is "workspaces=" of wabi.conf (Settings ▸ Workspaces; 9 by default), read by the Config service.
Singleton {
    id: ws
    readonly property int total: Config.workspaces

    // 1…total and then the greater ones that exist now (special ones have a negative id: they do not go)
    readonly property var numbers: {
        const n = [];
        for (let i = 1; i <= total; i++) n.push(i);
        return n.concat(Hyprland.workspaces.values.map(w => w.id).filter(id => id > total).sort((a, b) => a - b));
    }
    // which monitor each workspace is saved on: { 4: "Lenovo Group Limited 0x9052", … }
    property var savedOn: ({})
    FileView {
        path: System.config + "/displays.tsv"
        watchChanges: true; onFileChanged: reload()
        onLoaded: {
            const out = {};
            for (const line of text().split("\n")) {
                if (/^\s*(#|$)/.test(line)) continue;
                const f = line.split("|");
                for (const part of (f[4] || "").split(",")) {
                    const m = part.trim().match(/^(\d+)(?:\s*-\s*(\d+))?$/);
                    if (!m) continue;
                    for (let n = Number(m[1]); n <= Number(m[2] || m[1]); n++) out[n] = f[0];
                }
            }
            ws.savedOn = out;
        }
    }
    function descOf(m) { return m ? (m.description || (m.lastIpcObject && m.lastIpcObject.description) || "") : "" }
    // the monitor (its name) a workspace belongs to: where it is now; if it does not exist, where it is saved (when that
    // monitor is connected); if not, the laptop's screen (or the first one)
    function ownerOf(num) {
        const w = find(num);
        if (w && w.monitor) return w.monitor.name;
        const mons = Hyprland.monitors.values;
        const saved = mons.find(m => descOf(m) === ws.savedOn[num]);
        if (saved) return saved.name;
        const home = mons.find(m => /^eDP/.test(m.name)) || mons[0];
        return home ? home.name : "";
    }
    function numbersFor(monitor) {
        if (!monitor || Hyprland.monitors.values.length <= 1) return numbers;
        return numbers.filter(n => ownerOf(n) === monitor.name);
    }
    function find(num) {
        const v = Hyprland.workspaces.values;
        for (let i = 0; i < v.length; i++) if (v[i].id === num) return v[i];
        return null;
    }
    // state of workspace "num" (the same in every bar):
    //   here = has the focus · shown = visible on another monitor · windows = has windows
    // workspaces visible on each monitor; as a property, the bars find out at once when any of them changes
    readonly property var shownIds: Hyprland.monitors.values.map(m => m.activeWorkspace ? m.activeWorkspace.id : -1)

    function stateOf(num, monitor) {
        const w = find(num), focus = Hyprland.focusedWorkspace;
        const here = !!focus && focus.id === num;
        return {
            here: here,
            // visible on some other monitor: every bar shows the same (filled = here, ring = seen on another)
            shown: !here && shownIds.indexOf(num) >= 0,
            windows: !!w && w.toplevels.values.length > 0
        };
    }
}
