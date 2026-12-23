import QtQuick
import QtQuick.Layouts
import Quickshell.Io
import Wabi
import qs.services

// Hub ▸ Settings ▸ System: the computer at a glance (scripts/wabi-sysinfo): its name with the seal, then a tile per
// thing (processor, memory and disk with their bar, time on) and the software with "Update everything".
// The bars go amber over 80 % and red over 90 %.
ColumnLayout {
    id: page
    spacing: Theme.gapLarge
    property var info: ({})
    Process {
        id: read
        running: true
        command: [System.script("wabi-sysinfo")]
        stdout: StdioCollector { onStreamFinished: { try { page.info = JSON.parse(text) } catch (e) {} } }
    }
    Timer { interval: 5000; running: true; repeat: true; onTriggered: read.running = true }     // memory moves
    function gb(mb) { return (mb / 1024).toFixed(1) + " GB" }
    function uptime(s) {
        if (!s) return "…";
        const d = Math.floor(s / 86400), h = Math.floor(s % 86400 / 3600), m = Math.floor(s % 3600 / 60);
        return [d ? I18n.t("hub.system.d", d) : "", h ? I18n.t("hub.system.h", h) : "", !d ? I18n.t("hub.system.min", m) : ""].filter(x => x).join(" ");
    }
    function levelColor(v) { return v > 0.9 ? Theme.fixedRed : v > 0.8 ? Theme.amber : Theme.c.primary }

    // ---- the computer: seal, name, what it runs ----
    RowLayout {
        Layout.fillWidth: true
        spacing: Theme.gapLarge
        Seal { size: Theme.sealSize + Theme.gapLarge * 2 }
        ColumnLayout {
            spacing: 0
            Label { text: page.info.host || "…"; strong: true; font.pixelSize: Theme.fontDisplay }
            Label { text: (page.info.os || "WabiSabi OS") + " " + (page.info.wabi || "…"); color: Theme.c.primary }
            Note { visible: !!page.info.meaning; text: page.info.meaning || "" }
            Note { text: "Linux " + (page.info.kernel || "") }
        }
    }

    // ---- a tile per thing ----
    GridLayout {
        Layout.fillWidth: true
        columns: 2; columnSpacing: Theme.gapLarge; rowSpacing: Theme.gapLarge
        Repeater {
            model: [
                { icon: "󰻠", label: "hub.system.cpu", value: page.info.cpu || "…", level: -1 },
                { icon: "󰔟", label: "hub.system.uptime", value: page.uptime(page.info.uptime), level: -1 },
                { icon: "󰍛", label: "hub.system.memory",
                  value: page.info.memTotal ? I18n.t("hub.system.of", page.gb(page.info.memUsed), page.gb(page.info.memTotal)) : "…",
                  level: page.info.memTotal ? page.info.memUsed / page.info.memTotal : -1 },
                { icon: "󰋊", label: "hub.system.disk",
                  value: page.info.diskTotal ? I18n.t("hub.system.of", page.info.diskUsed + " GB", page.info.diskTotal + " GB") : "…",
                  level: page.info.diskTotal ? page.info.diskUsed / page.info.diskTotal : -1 }
            ]
            Rectangle {
                required property var modelData
                Layout.fillWidth: true
                implicitHeight: tile.implicitHeight + Theme.cardPadding * 2
                radius: Theme.radiusCard; color: Theme.fillCard
                border.width: Theme.borderWidth; border.color: Theme.lineIsland
                ColumnLayout {
                    id: tile
                    anchors { left: parent.left; right: parent.right; top: parent.top; margins: Theme.cardPadding }
                    spacing: Theme.gapMedium
                    RowLayout {
                        spacing: Theme.gapMedium
                        Rectangle {
                            implicitWidth: Theme.launcherTile; implicitHeight: Theme.launcherTile
                            radius: Theme.radiusControl; color: Qt.alpha(Theme.c.primary, 0.22)
                            Centered { box: parent; text: modelData.icon; font.family: Theme.iconFont; font.pixelSize: Theme.iconSizeRow; color: Theme.c.primary }
                        }
                        Note { text: I18n.t(modelData.label) }
                    }
                    Label { text: modelData.value; strong: true; elide: Text.ElideRight; Layout.fillWidth: true }
                    ProgressBar {
                        visible: modelData.level >= 0
                        Layout.fillWidth: true
                        value: Math.max(0, modelData.level); tint: page.levelColor(modelData.level)
                    }
                }
            }
        }
    }

    // ---- the software ----
    SettingCard {
        title: I18n.t("hub.system.software")
        Repeater {
            model: [["wabisabi-shell", page.info.wabi, "󰌪"], ["Hyprland", page.info.hyprland, ""], ["Quickshell", page.info.quickshell, "󰘦"],
                    ["Linux", page.info.kernel, "󰌽"]]
            RowLayout {
                required property var modelData
                Layout.fillWidth: true
                spacing: Theme.gapMedium
                Label { text: modelData[2]; font.family: Theme.iconFont; font.pixelSize: Theme.iconSize; color: Theme.c.text_dim }
                Label { text: modelData[0]; Layout.fillWidth: true }
                Label { text: modelData[1] || "…"; color: Theme.c.text_dim }
            }
        }
        RowLayout {
            Layout.fillWidth: true; Layout.topMargin: Theme.gapSmall
            Item { Layout.fillWidth: true }
            Button { text: I18n.t("hub.system.update"); active: true; onClicked: System.run(System.script("wabi-update")) }
        }
    }
}
