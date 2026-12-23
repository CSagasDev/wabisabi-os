import QtQuick
import QtQuick.Layouts
import Quickshell.Io
import Wabi
import qs.services

// Hub ▸ Settings ▸ Energy: when the computer is not used, after how long it locks, turns the screen off and suspends,
// chosen apart on battery and plugged in, and for each performance profile (scripts/wabi-idle; saved in wabi.conf).
// The profile edited is chosen at the top; the one in use says so, and "Use this one" puts it.
ColumnLayout {
    id: page
    spacing: Theme.gapLarge
    property var info: ({ active: "balanced", power: "bat", values: {} })
    property string editing: ""
    readonly property string shown: editing !== "" ? editing : info.active
    readonly property var profiles: [["power-saver", "󰌪", "battery.mode_saver"], ["balanced", "󰾅", "battery.mode_balanced"],
                                     ["performance", "󰓅", "battery.mode_performance"]]
    function read() { ask.running = true }
    Process {
        id: ask
        running: true
        command: [System.script("wabi-idle"), "get"]
        stdout: StdioCollector { onStreamFinished: { try { page.info = JSON.parse(text) } catch (e) {} } }
    }
    function val(power, action) {
        const p = info.values[shown];
        return p && p[power] ? p[power][action] : 0;
    }
    function set(power, action, minutes) {
        // shown at once; the script saves it (and in Wabi applies it)
        const v = JSON.parse(JSON.stringify(info.values));
        if (v[shown] && v[shown][power]) v[shown][power][action] = minutes;
        info = { active: info.active, power: info.power, values: v };
        System.run(System.script("wabi-idle") + " set " + shown + " " + power + " " + action + " " + minutes);
    }
    function profileName(id) { const p = profiles.find(x => x[0] === id); return p ? I18n.t(p[2]) : id }

    Title { text: I18n.t("hub.page.energy") }
    SettingCard {
        title: I18n.t("hub.energy.profile"); detail: I18n.t("hub.energy.profile_detail")
        RowLayout {
            spacing: Theme.gapSmall
            Repeater {
                model: page.profiles
                Button {
                    required property var modelData
                    icon: modelData[1]
                    text: I18n.t(modelData[2]) + (modelData[0] === page.info.active ? "  ·  " + I18n.t("hub.lock.in_use") : "")
                    active: page.shown === modelData[0]
                    onClicked: page.editing = modelData[0]
                }
            }
            Item { Layout.fillWidth: true }
            Button {
                visible: page.shown !== page.info.active
                text: I18n.t("hub.energy.use_this")
                tinted: true
                onClicked: { System.run(System.script("wabi-battery") + " profile " + page.shown); useLater.restart() }
            }
            Timer { id: useLater; interval: 600; onTriggered: { page.editing = ""; page.read() } }
        }
    }
    SettingCard {
        title: I18n.t("hub.energy.idle", page.profileName(page.shown)); detail: I18n.t("hub.energy.idle_detail")
        GridLayout {
            Layout.fillWidth: true
            columns: 3; columnSpacing: Theme.gapLarge * 2; rowSpacing: Theme.gapMedium
            Item { Layout.fillWidth: true; implicitHeight: 1 }
            Note { text: "󰁹  " + I18n.t("hub.energy.on_battery") + (page.info.power === "bat" ? "  ·  " + I18n.t("hub.energy.now") : "")
                   Layout.alignment: Qt.AlignHCenter }
            Note { text: "󰚥  " + I18n.t("hub.energy.plugged") + (page.info.power === "ac" ? "  ·  " + I18n.t("hub.energy.now") : "")
                   Layout.alignment: Qt.AlignHCenter }
            Label { text: "󰌾   " + I18n.t("hub.energy.lock"); Layout.fillWidth: true }
            TimeStepper { Layout.alignment: Qt.AlignHCenter; minutes: page.val("bat", "lock"); onChanged: m => page.set("bat", "lock", m) }
            TimeStepper { Layout.alignment: Qt.AlignHCenter; minutes: page.val("ac", "lock"); onChanged: m => page.set("ac", "lock", m) }
            Label { text: "󰶐   " + I18n.t("hub.energy.off"); Layout.fillWidth: true }
            TimeStepper { Layout.alignment: Qt.AlignHCenter; minutes: page.val("bat", "off"); onChanged: m => page.set("bat", "off", m) }
            TimeStepper { Layout.alignment: Qt.AlignHCenter; minutes: page.val("ac", "off"); onChanged: m => page.set("ac", "off", m) }
            Label { text: "󰒲   " + I18n.t("hub.energy.suspend"); Layout.fillWidth: true }
            TimeStepper { Layout.alignment: Qt.AlignHCenter; minutes: page.val("bat", "suspend"); onChanged: m => page.set("bat", "suspend", m) }
            TimeStepper { Layout.alignment: Qt.AlignHCenter; minutes: page.val("ac", "suspend"); onChanged: m => page.set("ac", "suspend", m) }
        }
    }
    Note { visible: System.test; text: I18n.t("hub.energy.test_note"); Layout.fillWidth: true; wrapMode: Text.WordWrap }
}
