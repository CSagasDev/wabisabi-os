import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import Wabi
import qs.services

// Hub ▸ Settings ▸ Displays: each monitor with its resolution, scale, position and brightness. It is saved per monitor
// MODEL (scripts/wabi-displays set → config/wabi/displays.tsv → config/hypr/displays.lua): a monitor keeps its settings
// on any port. Inside the test (Omarchy) it is only saved; Wabi applies it.
ColumnLayout {
    id: page
    spacing: Theme.gapLarge
    property var monitors: []
    property var saved: ({})                 // description → { mode, scale, position }

    Process {
        running: true
        command: ["hyprctl", "-j", "monitors", "all"]
        stdout: StdioCollector { onStreamFinished: { try { page.monitors = JSON.parse(text) } catch (e) { page.monitors = [] } } }
    }
    FileView {
        path: System.config + "/displays.tsv"
        watchChanges: true; onFileChanged: reload()
        onLoaded: {
            const out = {};
            for (const line of text().split("\n")) {
                if (/^\s*(#|$)/.test(line)) continue;
                const f = line.split("|");
                out[f[0]] = { mode: f[1] || "preferred", scale: f[2] || "", position: f[3] || "auto" };
            }
            page.saved = out;
        }
    }
    function set(desc, field, value) {
        System.run(System.script("wabi-displays") + " set '" + desc.replace(/'/g, "'\\''") + "' " + field + " '" + value + "'");
    }
    // the modes worth offering: each resolution once, at its best refresh, the biggest first (at most 4)
    function modes(m) {
        const best = {};
        for (const s of m.availableModes || []) {
            const r = /^(\d+)x(\d+)@([\d.]+)Hz$/.exec(s);
            if (!r) continue;
            const key = r[1] + "x" + r[2], hz = parseFloat(r[3]);
            if (!best[key] || best[key].hz < hz) best[key] = { w: +r[1], h: +r[2], hz: hz };
        }
        const list = Object.values(best).sort((a, b) => b.w * b.h - a.w * a.h).slice(0, 4);
        return [{ value: "preferred", label: I18n.t("hub.displays.auto") }]
            .concat(list.map(x => ({ value: x.w + "x" + x.h + "@" + x.hz.toFixed(2), label: x.w + "×" + x.h + " · " + Math.round(x.hz) + " Hz" })));
    }

    Title { text: I18n.t("hub.page.displays") }
    Repeater {
        model: page.monitors
        SettingCard {
            required property var modelData
            readonly property var mine: page.saved[modelData.description] || ({})
            title: (modelData.name.startsWith("eDP") ? "󰌢  " : "󰍹  ") + modelData.name
            detail: modelData.description + " · " + modelData.width + "×" + modelData.height + " · " + Math.round(modelData.refreshRate) + " Hz"
            SettingRow {
                label: I18n.t("hub.displays.resolution")
                Segmented {
                    options: page.modes(modelData)
                    current: mine.mode || "preferred"
                    onChosen: v => page.set(modelData.description, "mode", v)
                }
            }
            SettingRow {
                label: I18n.t("hub.displays.scale")
                Segmented {
                    options: ["1", "1.25", "1.5", "1.75", "2"].map(x => ({ value: x, label: x + "×" }))
                    current: mine.scale || String(modelData.scale)
                    onChosen: v => page.set(modelData.description, "scale", v)
                }
            }
            SettingRow {
                label: I18n.t("hub.displays.position")
                Segmented {
                    options: [["auto", "pos_auto"], ["auto-left", "pos_left"], ["auto-right", "pos_right"], ["auto-up", "pos_up"], ["auto-down", "pos_down"]]
                             .map(x => ({ value: x[0], label: I18n.t("displays." + x[1]) }))
                    current: mine.position || "auto"
                    onChosen: v => page.set(modelData.description, "position", v)
                }
            }
            SettingRow {
                label: I18n.t("hub.displays.brightness")
                detail: modelData.name.startsWith("eDP") && Brightness.present ? Math.round(Brightness.level * 100) + " %" : ""
                Bubble { text: "󰃞"; inPanel: true; onClicked: Brightness.change(-10, modelData.name) }
                Bubble { text: "󰃠"; inPanel: true; onClicked: Brightness.change(10, modelData.name) }
            }
        }
    }
    Note { visible: System.test; text: I18n.t("hub.displays.test_note"); Layout.fillWidth: true; wrapMode: Text.WordWrap }
}
