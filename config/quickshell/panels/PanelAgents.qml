import QtQuick
import Wabi
import QtQuick.Layouts
import qs.components
import qs.services

// Claude Code: open sessions, usage (session, week, model) and buttons to open or resume.
// Data from the Claude service (scripts/wabi-agents), every 15 s while open. In the test the buttons only announce
// (in the panel's status line), like the wifi and Bluetooth actions.
PanelFrame {
    id: pAg
    Component.onCompleted: { host.message = ""; Claude.refresh(true) }       // opening it asks for fresh data
    function open(cmd) {
        if (System.test) { host.message = I18n.t("agents.test_open", cmd); return }
        host.closePanel();
        System.run(cmd);
    }
    // the data is the Claude service's (the same as the bar's); open, it refreshes every 15 s (the script's cache decides
    // if that reaches the server)
    readonly property var usage: Claude.usage
    Timer { interval: 15000; running: true; repeat: true; onTriggered: Claude.refresh(false) }
    Heading { icon: "󰚩"; text: I18n.t("agents.title") }
    Subtitle { text: I18n.t("agents.open_sessions") }
    Repeater {
        model: pAg.usage.sessions
        // filled dot = working; dim = waiting for you
        RowLayout {
            required property var modelData
            Layout.fillWidth: true; spacing: Theme.gapMedium
            Rectangle { implicitWidth: Theme.statusDot; implicitHeight: Theme.statusDot; radius: Theme.statusDot / 2
                        color: modelData.working ? Theme.c.primary : Qt.alpha(Theme.c.text_dim, 0.45) }
            Label { text: modelData.name || I18n.t("agents.unnamed"); elide: Text.ElideRight; Layout.fillWidth: true }
            Note { text: modelData.working ? I18n.t("agents.working") : I18n.t("agents.waiting")
                   color: modelData.working ? Theme.c.primary : Theme.c.text_dim }
        }
    }
    Subtitle { text: I18n.t("agents.usage") }
    Repeater {
        model: [[Claude.sessionText, pAg.usage.session.pct], [Claude.weekText, pAg.usage.week.pct], [Claude.modelText, pAg.usage.model.pct]]
        ColumnLayout {
            required property var modelData
            Layout.fillWidth: true; Layout.topMargin: Theme.gapTiny; spacing: Theme.gapSmall
            Detail { text: modelData[0] }
            ProgressBar { Layout.fillWidth: true; value: modelData[1] / 100 }
        }
    }
    RowLayout {
        Layout.fillWidth: true; Layout.topMargin: Theme.gapSmall; spacing: Theme.gapMedium     // same width (preferredWidth 1): two of 152, even
        Button { Layout.fillWidth: true; Layout.preferredWidth: 1; text: I18n.t("agents.new_session"); onClicked: pAg.open("foot -D ~ claude") }
        Button { Layout.fillWidth: true; Layout.preferredWidth: 1; text: I18n.t("agents.resume_session"); onClicked: pAg.open("foot -D ~ claude --resume") }
    }
    Detail { visible: pAg.host.message !== ""; text: pAg.host.message; color: Theme.c.primary }
}
