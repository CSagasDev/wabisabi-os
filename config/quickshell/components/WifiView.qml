import QtQuick
import Wabi
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import qs.services

// wifi: turn on, the connected network (current speed, IP and ping), nearby networks and, inside the same view, the
// password of a new network. Networks and measurements are read only while it exists; actions go through
// scripts/wabi-network (in the test they only announce). Used by the bar's panel and by the Hub.
ColumnLayout {
    id: pWifi
    required property var host       // runs the actions and keeps their answer: the bar (panel) or an ActionHost (Hub)
    Layout.fillWidth: true
    spacing: Theme.panelSpacing
    property var info: ({ enabled: true, networks: [] })
    property string selected: ""
    property bool confirming: false
    function net(args) { host.run([System.script("wabi-network")].concat(args)) }
    readonly property bool hasWifi: info.hasWifi !== false          // a desktop computer may have only the cable
    readonly property bool connected: (info.networks || []).some(r => r.active)
    WifiStats { id: stats }             // it measures only while the panel exists
    Component.onCompleted: { host.message = ""; Quickshell.execDetached([System.script("wabi-network"), "scan"]) }
    Process {
        id: readNetworks
        command: [System.script("wabi-network"), "status"]
        stdout: StdioCollector { onStreamFinished: { try { pWifi.info = JSON.parse(text) } catch (e) {} } }
    }
    Timer { interval: 4000; running: true; repeat: true; triggeredOnStart: true; onTriggered: readNetworks.running = true }
    RowLayout {
        Layout.fillWidth: true
        Heading { icon: Network.icon; text: I18n.t(pWifi.hasWifi ? "wifi.title" : "wifi.ethernet"); Layout.fillWidth: true }
        Toggle { visible: pWifi.hasWifi; active: pWifi.info.enabled; onClicked: pWifi.net([pWifi.info.enabled ? "disable" : "enable"]) }
    }
    Detail { visible: pWifi.hasWifi && !pWifi.info.enabled; text: I18n.t("wifi.is_off") }
    // by cable: said on top, and with its numbers when it is what is being used
    InfoBox {
        visible: pWifi.info.wired === true
        Label { text: pWifi.hasWifi ? I18n.t("wifi.ethernet") + " · " + I18n.t("wifi.connected") : I18n.t("wifi.connected"); strong: true; Layout.fillWidth: true; Layout.bottomMargin: Theme.gapTiny }
        InfoRow {
            visible: !pWifi.connected
            label: I18n.t("wifi.speed")
            Label { text: "↓ " + stats.readable(stats.down); Layout.fillWidth: true; Layout.preferredWidth: 1 }
            Label { text: "↑ " + stats.readable(stats.up); Layout.fillWidth: true; Layout.preferredWidth: 1 }
        }
        InfoRow { visible: !pWifi.connected; label: I18n.t("wifi.ip"); value: stats.ip || "…" }
        InfoRow { visible: !pWifi.connected; label: I18n.t("wifi.ping"); value: stats.pingText; tint: stats.ping === -1 ? Theme.fixedRed : Theme.c.text }
    }
    Detail { visible: !pWifi.hasWifi && pWifi.info.wired === false; text: I18n.t("wifi.no_network") }
    // the connected network: its name on top, current speed (down and up in fixed columns, so they do not dance),
    // IP, ping and, if it advertises on 2.4 and 5 GHz with the same name, the band (automatic by default; the chosen one is
    // saved in its connection: wabi-network band, in the test it only announces)
    InfoBox {
        id: networkBox
        readonly property var active: (pWifi.info.networks || []).find(r => r.active) || null
        readonly property var current: pWifi.info.current || null
        visible: pWifi.info.enabled && pWifi.connected && stats.iface !== ""
        Label { text: networkBox.active ? networkBox.active.ssid : ""; strong: true; elide: Text.ElideRight
                Layout.fillWidth: true; Layout.bottomMargin: Theme.gapTiny }
        InfoRow {
            label: I18n.t("wifi.speed")
            Label { text: "↓ " + stats.readable(stats.down); Layout.fillWidth: true; Layout.preferredWidth: 1 }
            Label { text: "↑ " + stats.readable(stats.up); Layout.fillWidth: true; Layout.preferredWidth: 1 }
        }
        InfoRow { label: I18n.t("wifi.ip"); value: stats.ip || "…" }
        InfoRow { label: I18n.t("wifi.ping"); value: stats.pingText; tint: stats.ping === -1 ? Theme.fixedRed : Theme.c.text }
        InfoRow {
            visible: !!networkBox.current && networkBox.current.dualBand
            label: I18n.t("wifi.band")
            Row {
                spacing: Theme.gap
                Repeater {
                    model: [["auto", I18n.t("wifi.band_auto")], ["2.4", "2.4"], ["5", "5 GHz"]]
                    Button {
                        required property var modelData
                        implicitHeight: Theme.controlHeightSmall; margin: Theme.controlMarginSmall
                        text: modelData[1]
                        active: !!networkBox.current && networkBox.current.band === modelData[0]
                        onClicked: if (!active) pWifi.net(["band", networkBox.current.connection, modelData[0]])
                    }
                }
            }
        }
    }
    Repeater {
        model: pWifi.info.networks
        ColumnLayout {
            id: oneNetwork
            required property var modelData
            readonly property bool needsPassword: !modelData.known && modelData.secure && !modelData.active
            Layout.fillWidth: true; spacing: 0
            ListRow {
                icon: modelData.icon; text: modelData.ssid
                detail: modelData.active ? I18n.t("wifi.connected") : (modelData.known ? I18n.t("wifi.saved") : (modelData.secure ? "󰌾  " + I18n.t("wifi.secured") : I18n.t("wifi.open")))
                highlighted: modelData.active || pWifi.selected === modelData.ssid
                onClicked: { pWifi.selected = pWifi.selected === modelData.ssid ? "" : modelData.ssid; pWifi.confirming = false }
            }
            ColumnLayout {
                visible: pWifi.selected === modelData.ssid
                Layout.fillWidth: true; Layout.topMargin: Theme.gap; spacing: Theme.gap
                Detail { visible: oneNetwork.needsPassword; text: I18n.t("wifi.password_hint") }
                Rectangle {         // password field: like a button; while typing it carries its fixed smile
                    visible: oneNetwork.needsPassword
                    Layout.fillWidth: true; implicitHeight: Theme.controlHeight; radius: Theme.radiusControl
                    color: password.focus ? Theme.fillHover : Theme.fill
                    border.width: Theme.borderWidth; border.color: password.focus ? Theme.lineSelected : Theme.line
                    TextInput {
                        id: password
                        anchors { fill: parent; leftMargin: Theme.controlMargin; rightMargin: Theme.controlMargin }
                        verticalAlignment: TextInput.AlignVCenter
                        renderType: Text.NativeRendering    // like Label (see Label.qml)
                        echoMode: TextInput.Password; color: Theme.c.text; font.family: Theme.fontFamily; font.pixelSize: Theme.fontText
                        selectionColor: Theme.c.primary; selectedTextColor: Theme.c.on_primary
                        focus: pWifi.selected === modelData.ssid
                        onAccepted: pWifi.net(["connect", modelData.ssid, text])
                    }
                    Smile { visible: password.focus; radius: Theme.radiusControl }
                }
                RowLayout {
                    spacing: Theme.gap
                    Button { visible: !pWifi.confirming && !modelData.active && (modelData.known || !modelData.secure); text: I18n.t("wifi.connect")
                             onClicked: pWifi.net(["connect", modelData.ssid]) }
                    Button { visible: !pWifi.confirming && modelData.active; text: I18n.t("wifi.disconnect")
                             onClicked: pWifi.net(["disconnect", modelData.ssid]) }
                    Button { visible: !pWifi.confirming && modelData.known; text: I18n.t("wifi.forget"); danger: true; onClicked: pWifi.confirming = true }
                    Detail { visible: pWifi.confirming; text: I18n.t("wifi.forget_question"); Layout.fillWidth: false }
                    Button { visible: pWifi.confirming; text: I18n.t("common.yes"); danger: true
                             onClicked: { pWifi.net(["forget", modelData.ssid]); pWifi.confirming = false } }
                    Button { visible: pWifi.confirming; text: I18n.t("common.no"); onClicked: pWifi.confirming = false }
                }
            }
        }
    }
    Detail { visible: pWifi.host.message !== ""; text: pWifi.host.message; color: Theme.c.primary }
}
