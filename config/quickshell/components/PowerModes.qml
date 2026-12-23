import QtQuick
import QtQuick.Layouts
import Wabi
import qs.services

// the power modes (Saving · Balanced · Performance): the battery panel's and the performance panel's. Only the ones the
// computer has (available); with fewer than two there is nothing to choose and it hides.
ColumnLayout {
    id: modes
    property string profile: ""
    property var available: ["power-saver", "balanced", "performance"]
    signal chosen(string mode)
    visible: available.length > 1
    Layout.fillWidth: true
    spacing: Theme.panelSpacing
    Subtitle { text: I18n.t("battery.power_mode") }
    RowLayout {
        Layout.fillWidth: true; spacing: Theme.gap
        Repeater {
            model: [["power-saver", "󰌪", "battery.mode_saver"], ["balanced", "󰾅", "battery.mode_balanced"], ["performance", "󰓅", "battery.mode_performance"]]
                   .filter(m => modes.available.indexOf(m[0]) >= 0)
            Button {
                required property var modelData
                Layout.fillWidth: true; Layout.preferredWidth: 1     // same width: three of 100
                icon: modelData[1]; text: I18n.t(modelData[2])
                active: modes.profile === modelData[0]
                onClicked: { System.run(System.script("wabi-battery") + " profile " + modelData[0]); modes.chosen(modelData[0]) }
            }
        }
    }
}
