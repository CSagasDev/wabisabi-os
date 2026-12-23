import QtQuick
import QtQuick.Layouts
import Wabi
import qs.components
import qs.services

// performance: the battery's place in a computer without one. Processor and memory with their level, the processor's
// temperature (if a sensor says it) and the power mode (if the computer lets you change it).
PanelFrame {
    id: pPerf
    Component.onCompleted: Performance.watching = true
    Component.onDestruction: Performance.watching = false
    readonly property var info: Performance.info
    function gb(mb) { return (mb / 1024).toFixed(1) }
    Timer { id: soon; interval: 500; onTriggered: Performance.refresh() }      // the mode just chosen, without waiting

    Heading { icon: Performance.icon; text: I18n.t("performance.title"); Layout.fillWidth: true }
    Repeater {
        model: [
            { label: I18n.t("performance.cpu"), value: Math.round(Performance.cpu * 100) + " %", level: Performance.cpu },
            { label: I18n.t("performance.memory"), level: pPerf.info.memTotal ? pPerf.info.memUsed / pPerf.info.memTotal : 0,
              value: pPerf.info.memTotal ? I18n.t("hub.system.of", pPerf.gb(pPerf.info.memUsed), pPerf.gb(pPerf.info.memTotal) + " GB") : "…" }
        ]
        ColumnLayout {
            required property var modelData
            Layout.fillWidth: true; spacing: Theme.gapSmall
            RowLayout {
                Layout.fillWidth: true
                Label { text: modelData.label; Layout.fillWidth: true }
                Label { text: modelData.value; strong: true }
            }
            ProgressBar { Layout.fillWidth: true; value: modelData.level }
        }
    }
    RowLayout {
        visible: pPerf.info.temp !== null
        Layout.fillWidth: true
        Label { text: I18n.t("performance.temp"); Layout.fillWidth: true }
        Label { text: pPerf.info.temp + " °C"; strong: true; color: Performance.hot ? Theme.fixedRed : Theme.c.text }
    }
    PowerModes { profile: pPerf.info.profile; available: pPerf.info.profiles; onChosen: soon.restart() }
}
