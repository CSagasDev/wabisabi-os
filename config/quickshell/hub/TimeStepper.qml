import QtQuick
import Wabi
import qs.services

// a time chosen with ‹ ›: 1, 2, 5, 10, 15, 30 min, 1 h or never (0). changed(minutes) when another is chosen.
Row {
    id: st
    property int minutes: 0
    signal changed(int minutes)
    readonly property var steps: [1, 2, 5, 10, 15, 30, 60, 0]
    readonly property int at: Math.max(0, steps.indexOf(minutes))
    function text(m) { return m === 0 ? I18n.t("hub.energy.never") : m === 60 ? "1 h" : m + " min" }
    spacing: Theme.gapSmall
    Button { text: "‹"; enabled: st.at > 0; opacity: enabled ? 1 : 0.35; onClicked: st.changed(st.steps[st.at - 1]) }
    Label {
        anchors.verticalCenter: parent.verticalCenter
        width: Theme.valueWidth * 2; horizontalAlignment: Text.AlignHCenter
        text: st.text(st.minutes); strong: true
        color: st.minutes === 0 ? Theme.c.text_dim : Theme.c.text
    }
    Button { text: "›"; enabled: st.at < st.steps.length - 1; opacity: enabled ? 1 : 0.35; onClicked: st.changed(st.steps[st.at + 1]) }
}
