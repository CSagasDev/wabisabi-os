import QtQuick
import Wabi
import QtQuick.Layouts
import Quickshell.Io
import Quickshell.Services.UPower
import qs.components
import qs.services

// battery: percentage, consumption or charge in W and the time it fills or runs out (UPower); time, health
// (scripts/wabi-battery, every 10 s while open) and charge cycles; and power mode
PanelFrame {
    id: pBat
    property var info: ({ percent: Battery.percent, text: "", health: "", profile: "" })
    // fixed red with the same rule as its bar bubble
    readonly property bool low: !Battery.plugged && Battery.percent <= 15

    // consumption (discharging) or charge (charging) in W; 0 = UPower does not know (e.g. full): it is not shown
    readonly property var dev: Battery.device
    readonly property bool charging: !!dev && dev.state === UPowerDeviceState.Charging
    readonly property real watts: dev ? Math.abs(dev.changeRate) : 0
    // at what time it fills or runs out, from the time left (seconds)
    readonly property real remaining: !dev ? 0 : (charging ? dev.timeToFull : (Battery.plugged ? 0 : dev.timeToEmpty))
    readonly property string clockTime: remaining > 0 ? Clock.timeOf(new Date(Clock.now.getTime() + remaining * 1000)) : ""
    // charge cycles: counted by the battery itself (some say 0: they do not know, it is not shown)
    property int cycles: 0
    Process {
        running: true
        command: ["sh", "-c", "cat /sys/class/power_supply/BAT*/cycle_count 2>/dev/null | head -n1"]
        stdout: StdioCollector { onStreamFinished: pBat.cycles = parseInt(text) || 0 }
    }
    Process {
        id: readBattery
        command: [System.script("wabi-battery"), "panel"]
        stdout: StdioCollector { onStreamFinished: { try { pBat.info = JSON.parse(text) } catch (e) {} } }
    }
    Timer { interval: 10000; running: true; repeat: true; triggeredOnStart: true; onTriggered: readBattery.running = true }
    RowLayout {
        Layout.fillWidth: true
        Heading { icon: Battery.icon; text: I18n.t("battery.title"); Layout.fillWidth: true }
        Label { text: Battery.percent + " %"; color: pBat.low ? Theme.fixedRed : Theme.c.text; font.pixelSize: Theme.fontBig; strong: true }
    }
    ProgressBar { Layout.fillWidth: true; value: Battery.percent / 100; tint: pBat.low ? Theme.fixedRed : Theme.c.primary }
    Detail { text: pBat.info.text }
    // the loose data, together in a box with its name on the left
    InfoBox {
        InfoRow { visible: pBat.clockTime !== ""; label: pBat.charging ? I18n.t("battery.fills") : I18n.t("battery.runs_out"); value: I18n.t("battery.at_time", pBat.clockTime) }
        InfoRow { visible: pBat.watts >= 0.05; label: pBat.charging ? I18n.t("battery.charge") : I18n.t("battery.consumption"); value: pBat.watts.toFixed(1) + " W" }
        InfoRow { label: I18n.t("battery.health"); value: pBat.info.health ? I18n.t("battery.of_original", pBat.info.health) : "…" }
        InfoRow { visible: pBat.cycles > 0; label: I18n.t("battery.cycles"); value: I18n.tn("battery.charge_cycles", pBat.cycles, pBat.cycles) }
    }
    PowerModes { profile: pBat.info.profile }
}
