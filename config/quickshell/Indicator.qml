import QtQuick
import Wabi
import Quickshell
import Quickshell.Wayland
import Quickshell.Hyprland
import qs.components
import qs.services

// on-screen indicator (replaces swayosd): when the default output volume changes, when the microphone is muted or
// unmuted, or when the brightness changes, a bubble comes out at the bottom center of the monitor with focus, with its icon
// and its level, and goes away by itself after 1.5 s.
// It does not matter who made the change (keys, panel, wpctl…): the value is watched, not the key.
// The window only exists while it shows (LazyLoader) and does not get in the mouse's way.
Scope {
    id: ind
    property bool showing: false
    property string icon: ""
    property real level: 0
    property bool muted: false          // muted: red icon

    // at startup, Pipewire delivers the volume for the first time: that is not a change
    property bool ready: false
    Timer { interval: 2000; running: true; onTriggered: ind.ready = true }
    Timer { id: hide; interval: Theme.timeIndicator; onTriggered: ind.showing = false }

    function show(icon, level, muted) {
        if (!ready) return;
        ind.icon = icon; ind.level = level; ind.muted = muted;
        showing = true;
        hide.restart();
    }
    function volume() {
        const s = Audio.output;
        if (!s || !s.ready || !s.audio) return;
        show(Audio.icon, s.audio.volume, s.audio.muted);
    }
    Connections {
        target: Audio.output ? Audio.output.audio : null
        function onVolumeChanged() { ind.volume() }
        function onMutedChanged() { ind.volume() }
    }
    // microphone: only when muted or unmuted (not its volume), with its level and the crossed-out icon if it is muted
    function microphone() {
        const s = Audio.input;
        if (!s || !s.ready || !s.audio) return;
        show(Audio.micIcon, s.audio.volume, s.audio.muted);
    }
    Connections {
        target: Audio.input ? Audio.input.audio : null
        function onMutedChanged() { ind.microphone() }
    }
    Connections {
        target: Brightness
        function onAdjusted() { ind.show(Brightness.lastIcon, Brightness.last, false) }   // laptop or external monitor
    }

    // the microphone one carries no bar (muting or unmuting is not a level): icon and what happened, in a pill
    // as wide as its text. It is recognized by its icon: microphone() puts Audio.micIcon.
    readonly property bool isMic: icon === Audio.micIcon
    readonly property string micText: muted ? I18n.t("indicator.mic_muted") : I18n.t("indicator.mic_on")

    LazyLoader {
        active: ind.showing
        PanelWindow {
            screen: Quickshell.screens.find(x => Hyprland.focusedMonitor && x.name === Hyprland.focusedMonitor.name) || Quickshell.screens[0]
            anchors.bottom: true
            margins.bottom: Theme.indicatorBottom
            exclusiveZone: 0
            implicitWidth: ind.isMic ? Math.ceil((Theme.indicatorHeight + micMetrics.advanceWidth + Theme.indicatorPad) / 2) * 2 : Theme.indicatorWidth
            implicitHeight: Theme.indicatorHeight
            TextMetrics { id: micMetrics; font.family: Theme.fontFamily; font.pixelSize: Theme.fontText; text: ind.micText }
            color: "transparent"
            mask: Region {}
            WlrLayershell.namespace: "wabi-indicator"
            WlrLayershell.layer: WlrLayer.Overlay
            // 240×40 pill: the icon goes in a 40 box (the center of its round end), then the level bar
            // (for reading only) and the percentage stuck to the right by its drawing. All even.
            // Microphone: icon + "Microphone muted/on" and 16 of margin on the right.
            Rectangle {
                id: pill
                anchors.fill: parent; radius: height / 2
                color: Qt.alpha(Theme.c.surface, Theme.surfaceAlpha("panels")); border.width: Theme.borderWidth; border.color: Theme.lineIsland
                // it comes in: rises a little and appears; the level moves smoothly instead of jumping
                property real rise: Theme.gapLarge
                transform: Translate { y: pill.rise }
                opacity: 0
                Component.onCompleted: { opacity = 1; rise = 0 }
                Behavior on opacity { NumberAnimation { duration: Theme.timeSwitch; easing.type: Theme.easing } }
                Behavior on rise { NumberAnimation { duration: Theme.timeSwitch; easing.type: Theme.easing } }
                property real level: ind.level
                Behavior on level { NumberAnimation { duration: Theme.timeSwitch; easing.type: Theme.easing } }
                Item {
                    width: Theme.indicatorHeight; height: Theme.indicatorHeight
                    Centered { text: ind.icon; font.family: Theme.iconFont; font.pixelSize: Theme.iconSizeBig
                               color: ind.muted ? Theme.fixedRed : Theme.c.text }
                }
                Item {          // microphone: the text after the icon
                    visible: ind.isMic
                    x: Theme.indicatorHeight; width: parent.width - Theme.indicatorHeight - Theme.indicatorPad; height: Theme.indicatorHeight
                    Centered { alignment: Qt.AlignLeft; asText: true; text: ind.micText
                               font.family: Theme.fontFamily; font.pixelSize: Theme.fontText; color: Theme.c.text }
                }
                ProgressBar {
                    visible: !ind.isMic
                    x: Theme.indicatorHeight; width: Theme.indicatorBar; anchors.verticalCenter: parent.verticalCenter
                    value: pill.level; tint: ind.muted ? Qt.alpha(Theme.c.text_dim, 0.5) : Theme.c.primary
                }
                Item {
                    visible: !ind.isMic
                    x: Theme.indicatorHeight + Theme.indicatorBar + Theme.gapMedium; width: Theme.indicatorHeight; height: Theme.indicatorHeight
                    Centered { alignment: Qt.AlignRight; text: Math.round(ind.level * 100) + " %"
                               font.family: Theme.fontFamily; font.pixelSize: Theme.fontText; color: Theme.c.text_dim }
                }
            }
        }
    }
}
