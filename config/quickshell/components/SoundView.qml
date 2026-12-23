import QtQuick
import Wabi
import QtQuick.Layouts
import Quickshell
import qs.services

// sound: output (and which device, when there is more than one), microphone (the same) and volume per app. The song
// has its own panel (panels/PanelMusic.qml, a click on it in the bar).
// All native: Pipewire and Mpris. Used by the bar's panel (compact: only the device in use, a click on "Output" or
// "Microphone" unfolds the others) and by the Hub (everything unfolded).
ColumnLayout {
    id: pAudio
    required property var host       // runs the actions and keeps their answer: the bar (panel) or an ActionHost (Hub)
    Layout.fillWidth: true
    spacing: Theme.panelSpacing
    property bool compact: false
    property bool showOutputs: !compact
    property bool showInputs: !compact

    Heading { icon: Audio.icon; text: I18n.t("audio.title") }
    DeviceHead {
        compact: pAudio.compact
        title: I18n.t("audio.output"); device: Audio.nodeName(Audio.output)
        many: Audio.outputs.length > 1; open: pAudio.showOutputs
        onToggled: pAudio.showOutputs = !pAudio.showOutputs
    }
    RowLayout {
        Layout.fillWidth: true; spacing: Theme.gapMedium
        Bubble { text: Audio.muted ? "󰝟" : "󰕾"; tint: Audio.muted ? Theme.fixedRed : Theme.c.text; inPanel: true
                 onClicked: if (Audio.output && Audio.output.audio) Audio.output.audio.muted = !Audio.output.audio.muted }
        Slider { Layout.fillWidth: true; value: Audio.volume
                 onMoved: v => { if (Audio.output && Audio.output.audio) Audio.output.audio.volume = v } }
        Label { text: Math.round(Audio.volume * 100) + " %"; color: Theme.c.text_dim
                Layout.preferredWidth: Theme.valueWidth; horizontalAlignment: Text.AlignRight }
    }
    Repeater {           // where it sounds: only when there is more than one (headphones, HDMI…)
        model: Audio.outputs.length > 1 && pAudio.showOutputs ? Audio.outputs : []
        ListRow {
            required property var modelData
            icon: /headphone|headset|auricular|bluez/i.test((modelData.description || "") + (modelData.name || "")) ? "󰋋"
                : /hdmi|displayport/i.test((modelData.description || "") + (modelData.name || "")) ? "󰍹" : "󰓃"
            text: Audio.nodeName(modelData)
            detail: modelData === Audio.output ? I18n.t("audio.in_use") : ""
            highlighted: modelData === Audio.output
            onClicked: { Audio.useOutput(modelData); if (pAudio.compact) pAudio.showOutputs = false }
        }
    }
    DeviceHead {
        compact: pAudio.compact
        title: I18n.t("audio.microphone"); device: Audio.nodeName(Audio.input)
        many: Audio.inputs.length > 1; open: pAudio.showInputs
        onToggled: pAudio.showInputs = !pAudio.showInputs
    }
    RowLayout {
        Layout.fillWidth: true; spacing: Theme.gapMedium
        readonly property var au: Audio.input ? Audio.input.audio : null
        Bubble { text: parent.au && parent.au.muted ? "󰍭" : "󰍬"; inPanel: true
                 tint: parent.au && parent.au.muted ? Theme.fixedRed : Theme.c.text
                 onClicked: if (parent.au) parent.au.muted = !parent.au.muted }
        Slider { Layout.fillWidth: true; value: parent.au ? parent.au.volume : 0
                 onMoved: v => { if (parent.au) parent.au.volume = v } }
        Label { text: Math.round((parent.au ? parent.au.volume : 0) * 100) + " %"; color: Theme.c.text_dim
                Layout.preferredWidth: Theme.valueWidth; horizontalAlignment: Text.AlignRight }
    }
    Repeater {           // what listens: only when there is more than one microphone
        model: Audio.inputs.length > 1 && pAudio.showInputs ? Audio.inputs : []
        ListRow {
            required property var modelData
            icon: /headphone|headset|auricular|bluez/i.test((modelData.description || "") + (modelData.name || "")) ? "󰋎" : "󰍬"
            text: Audio.nodeName(modelData)
            detail: modelData === Audio.input ? I18n.t("audio.in_use") : ""
            highlighted: modelData === Audio.input
            onClicked: { Audio.useInput(modelData); if (pAudio.compact) pAudio.showInputs = false }
        }
    }
    Subtitle { text: I18n.t("audio.per_app"); visible: Audio.apps.length > 0 }
    Repeater {
        model: Audio.apps
        RowLayout {
            required property var modelData
            Layout.fillWidth: true; spacing: Theme.gapMedium
            Label { text: Audio.nodeName(modelData); elide: Text.ElideRight; Layout.preferredWidth: Theme.appNameWidth }
            Slider { Layout.fillWidth: true; value: modelData.audio ? modelData.audio.volume : 0
                     onMoved: v => { if (modelData.audio) modelData.audio.volume = v } }
        }
    }
}
