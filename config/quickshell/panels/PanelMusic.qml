import QtQuick
import QtQuick.Effects
import QtQuick.Layouts
import Quickshell
import Wabi
import qs.components
import qs.services

// the music panel of the bar (a click on the song): the cover, the song, the time that goes by (dragging it seeks, when
// the player lets) and its buttons. All native (Mpris). Where it sounds and how loud is in the Sound panel.
PanelFrame {
    id: frame
    readonly property var p: Audio.player
    function time(s) { s = Math.max(0, Math.floor(s || 0)); return Math.floor(s / 60) + ":" + String(s % 60).padStart(2, "0") }
    // Mpris does not say where the song goes by itself: asked once a second while it plays
    Timer { interval: 1000; repeat: true; running: !!frame.p && frame.p.isPlaying; onTriggered: frame.p.positionChanged() }

    Heading { icon: "󰎆"; text: I18n.t("audio.now_playing") }
    RowLayout {
        Layout.fillWidth: true
        spacing: Theme.gapLarge
        Item {               // the cover, with rounded corners; without one, the note in a tinted square
            implicitWidth: Theme.sealSize * 2; implicitHeight: Theme.sealSize * 2
            Rectangle { anchors.fill: parent; radius: Theme.radiusCard; color: Qt.alpha(Theme.c.primary, 0.18) }
            Label { anchors.centerIn: parent; visible: cover.status !== Image.Ready; text: "󰎆"
                    font.family: Theme.iconFont; font.pixelSize: Theme.iconSizeBig * 2; color: Theme.c.primary }
            Image {
                id: cover; anchors.fill: parent; visible: false
                source: frame.p ? frame.p.trackArtUrl : ""
                fillMode: Image.PreserveAspectCrop; asynchronous: true
                sourceSize: Qt.size(Theme.sealSize * 4, Theme.sealSize * 4)
            }
            Rectangle { id: coverMask; anchors.fill: parent; radius: Theme.radiusCard; visible: false; layer.enabled: true }
            MultiEffect { anchors.fill: parent; visible: cover.status === Image.Ready; source: cover
                          maskEnabled: true; maskSource: coverMask; maskThresholdMin: 0.5; maskSpreadAtMin: 1.0 }
        }
        ColumnLayout {
            Layout.fillWidth: true
            spacing: Theme.gapTiny
            Label { text: frame.p ? frame.p.trackTitle : ""; strong: true; font.pixelSize: Theme.fontSub
                    elide: Text.ElideRight; Layout.fillWidth: true }
            Detail { text: frame.p ? frame.p.trackArtist : ""; elide: Text.ElideRight; wrapMode: Text.NoWrap; Layout.fillWidth: true }
            Note {
                text: { DesktopEntries.applications.values;     // recalculated if the apps were still being read
                        return [frame.p ? frame.p.trackAlbum : "", Audio.playerName(frame.p)].filter(x => x).join(" · ") }
                elide: Text.ElideRight; Layout.fillWidth: true
            }
        }
    }
    ColumnLayout {           // the time: what went by and how long it is
        visible: !!frame.p && frame.p.lengthSupported && frame.p.length > 0
        Layout.fillWidth: true
        spacing: Theme.gapTiny
        Slider {
            Layout.fillWidth: true
            enabled: !!frame.p && frame.p.canSeek
            value: frame.p && frame.p.length > 0 ? frame.p.position / frame.p.length : 0
            onMoved: v => { if (frame.p && frame.p.canSeek) frame.p.position = v * frame.p.length }
        }
        RowLayout {
            Layout.fillWidth: true
            Note { text: frame.time(frame.p ? frame.p.position : 0) }
            Item { Layout.fillWidth: true }
            Note { text: frame.time(frame.p ? frame.p.length : 0) }
        }
    }
    RowLayout {
        Layout.alignment: Qt.AlignHCenter; spacing: Theme.gapLarge
        Bubble { text: "󰒮"; size: Theme.iconSizeBig; diameter: Theme.bubbleBig; inPanel: true
                 enabled: !!frame.p && frame.p.canGoPrevious; onClicked: frame.p.previous() }
        Bubble { text: frame.p && frame.p.isPlaying ? "󰏤" : "󰐊"; size: Theme.iconSizeBig; diameter: Theme.bubbleBig; active: true
                 onClicked: if (frame.p) frame.p.togglePlaying() }
        Bubble { text: "󰒭"; size: Theme.iconSizeBig; diameter: Theme.bubbleBig; inPanel: true
                 enabled: !!frame.p && frame.p.canGoNext; onClicked: frame.p.next() }
    }
}
