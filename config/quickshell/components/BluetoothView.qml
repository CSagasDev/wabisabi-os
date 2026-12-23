import QtQuick
import Wabi
import QtQuick.Layouts
import qs.services

// Bluetooth: turn on, my devices (connect, forget) and nearby (pair). Actions go through scripts/wabi-bt (in the test
// they only announce); their answer shows below as a message. Used by the bar's panel and by the Hub.
ColumnLayout {
    id: pBt
    required property var host       // runs the actions and keeps their answer: the bar (panel) or an ActionHost (Hub)
    Layout.fillWidth: true
    spacing: Theme.panelSpacing
    Component.onCompleted: host.message = ""
    property string selected: ""
    property bool confirming: false
    function bt(args) { host.run([System.script("wabi-bt")].concat(args)) }
    RowLayout {
        Layout.fillWidth: true
        Heading { icon: "󰂯"; text: I18n.t("bluetooth.title"); Layout.fillWidth: true }
        Toggle { visible: Bt.present; active: Bt.enabled; onClicked: pBt.bt([Bt.enabled ? "disable" : "enable"]) }
    }
    Detail { visible: !Bt.enabled; text: I18n.t(Bt.present ? "bluetooth.is_off" : "bluetooth.none") }
    Subtitle { visible: Bt.enabled; text: I18n.t("bluetooth.my_devices") }
    Repeater {
        model: Bt.enabled ? Bt.devices.filter(d => d.paired) : []
        ColumnLayout {
            required property var modelData
            Layout.fillWidth: true; spacing: 0
            ListRow {
                icon: Bt.iconFor(modelData.icon); text: modelData.name || modelData.deviceName
                detail: modelData.connected ? (modelData.batteryAvailable ? I18n.t("bluetooth.connected_battery", Math.round(modelData.battery * 100)) : I18n.t("bluetooth.connected")) : I18n.t("bluetooth.disconnected")
                highlighted: modelData.connected || pBt.selected === modelData.address
                onClicked: { pBt.selected = pBt.selected === modelData.address ? "" : modelData.address; pBt.confirming = false }
            }
            RowLayout {
                visible: pBt.selected === modelData.address
                Layout.fillWidth: true; Layout.topMargin: Theme.gap; spacing: Theme.gap
                Button { visible: !pBt.confirming; text: modelData.connected ? I18n.t("bluetooth.disconnect") : I18n.t("bluetooth.connect")
                         onClicked: pBt.bt(["toggle", modelData.address]) }
                Button { visible: !pBt.confirming; text: I18n.t("bluetooth.forget"); danger: true; onClicked: pBt.confirming = true }
                Detail { visible: pBt.confirming; text: I18n.t("bluetooth.forget_question"); Layout.fillWidth: false }
                Button { visible: pBt.confirming; text: I18n.t("common.yes"); danger: true
                         onClicked: { pBt.bt(["forget", modelData.address]); pBt.confirming = false } }
                Button { visible: pBt.confirming; text: I18n.t("common.no"); onClicked: pBt.confirming = false }
            }
        }
    }
    Subtitle { visible: Bt.enabled && (Bt.adapter.discovering || nearby.count > 0); text: I18n.t("bluetooth.nearby") }
    Repeater {
        id: nearby
        model: Bt.enabled ? Bt.devices.filter(d => !d.paired && d.name && !/^([0-9A-F]{2}-){5}/.test(d.name)).slice(0, 6) : []
        ListRow {
            required property var modelData
            icon: Bt.iconFor(modelData.icon); text: modelData.name; detail: I18n.t("bluetooth.click_to_pair")
            onClicked: pBt.bt(["pair", modelData.address])
        }
    }
    Detail { visible: pBt.host.message !== ""; text: pBt.host.message; color: Theme.c.primary }
    ListRow {
        visible: Bt.enabled
        icon: Bt.adapter && Bt.adapter.discovering ? "󰑐" : "󰂰"
        text: Bt.adapter && Bt.adapter.discovering ? I18n.t("bluetooth.scanning") : I18n.t("bluetooth.scan")
        highlighted: Bt.adapter && Bt.adapter.discovering
        onClicked: if (!Bt.adapter.discovering) pBt.bt(["scan"])
    }
}
