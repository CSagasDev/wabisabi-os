import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import Wabi
import qs.services

// Hub ▸ Settings ▸ Workspaces: how many there are (wabi.conf workspaces=) and which ones each monitor opens with
// (config/wabi/displays.tsv, the 5th field: "1-3, 5"). Super+1…9 goes to each one.
ColumnLayout {
    id: page
    spacing: Theme.gapLarge
    property var saved: []                   // [{ desc, workspaces }] from displays.tsv
    property var connected: []               // [{ name, description }] from Hyprland
    // every monitor: the connected ones first (with what was saved for them), then the saved ones not connected now
    readonly property var monitors: {
        const out = connected.map(m => ({ desc: m.description, name: m.name, workspaces: (saved.find(x => x.desc === m.description) || {}).workspaces || "" }));
        for (const x of saved) if (!out.some(o => o.desc === x.desc)) out.push({ desc: x.desc, name: "", workspaces: x.workspaces });
        return out;
    }
    Process {
        running: true
        command: ["hyprctl", "-j", "monitors", "all"]
        stdout: StdioCollector { onStreamFinished: { try { page.connected = JSON.parse(text) } catch (e) {} } }
    }
    FileView {
        path: System.config + "/displays.tsv"
        watchChanges: true; onFileChanged: reload()
        onLoaded: {
            const out = [];
            for (const line of text().split("\n")) {
                if (/^\s*(#|$)/.test(line)) continue;
                const f = line.split("|");
                out.push({ desc: f[0], workspaces: f[4] || "" });
            }
            page.saved = out;
        }
    }

    Title { text: I18n.t("hub.page.workspaces") }
    SettingCard {
        title: I18n.t("hub.workspaces.count") + ": " + Config.workspaces; detail: I18n.t("hub.workspaces.count_detail")
        Segmented {
            options: [1, 2, 3, 4, 5, 6, 7, 8, 9, 10].map(n => ({ value: n, label: String(n) }))
            current: Config.workspaces
            onChosen: v => System.run(System.script("wabi-set") + " workspaces " + v)
        }
    }
    SettingCard {
        title: I18n.t("hub.workspaces.per_monitor"); detail: I18n.t("hub.workspaces.per_monitor_detail")
        Repeater {
            model: page.monitors
            SettingRow {
                required property var modelData
                label: modelData.name !== "" ? modelData.name : modelData.desc
                detail: modelData.name !== "" ? modelData.desc : I18n.t("hub.workspaces.not_connected")
                SearchField {
                    passEscape: true
                    id: field
                    width: Theme.sliderWidth
                    icon: "󰍺"; hint: "1-3, 5"
                    text: modelData.workspaces
                    onAccepted: System.run(System.script("wabi-displays") + " set '" + modelData.desc.replace(/'/g, "'\\''") + "' workspaces '" + field.text.replace(/[^0-9,\- ]/g, "") + "'")
                }
            }
        }
        Note { text: I18n.t("hub.workspaces.enter_saves"); Layout.fillWidth: true; wrapMode: Text.WordWrap }
    }
}
