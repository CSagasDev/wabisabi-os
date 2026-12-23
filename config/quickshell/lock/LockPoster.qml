import QtQuick
import QtQuick.Effects
import QtQuick.Layouts
import Wabi
import qs.services

// style "poster": the hour and the minutes huge, one over the other (the minutes in the primary), the date, the song
// if something is playing, the password; at the top right the state (battery, network, Bluetooth)
Item {
    id: style
    property alias box: password
    readonly property int hour: Clock.now.getHours()
    readonly property string hours: Config.clock12 ? String((hour + 11) % 12 + 1) : String(hour).padStart(2, "0")
    readonly property string minutes: String(Clock.now.getMinutes()).padStart(2, "0")

    // ---- the state, top right ----
    Row {
        anchors { top: parent.top; right: parent.right; margins: Theme.lockMargin }
        spacing: Theme.gap
        Repeater {
            model: [
                { icon: Battery.icon, text: Battery.percent + " %", show: Battery.present },
                { icon: Network.icon, text: Network.info.text || "", show: true },
                { icon: Bt.connected ? "󰂱" : "󰂯", text: "", show: Bt.enabled }
            ]
            Rectangle {
                required property var modelData
                visible: modelData.show
                height: Theme.controlHeight; width: chip.implicitWidth + Theme.controlMargin * 2
                radius: height / 2
                color: Qt.alpha(Theme.c.surface, Theme.surfaceAlpha("panels")); border.width: Theme.borderWidth; border.color: Theme.lineIsland
                Row {
                    id: chip; anchors.centerIn: parent; spacing: Theme.gapMedium
                    Label { text: modelData.icon; font.family: Theme.iconFont; font.pixelSize: Theme.iconSize }
                    Label { visible: modelData.text !== ""; text: modelData.text }
                }
            }
        }
    }

    ColumnLayout {
        anchors.centerIn: parent
        spacing: Theme.gapMedium
        // ---- the time, as a poster ----
        Label { Layout.alignment: Qt.AlignHCenter; text: style.hours; font.pixelSize: Theme.lockPosterSize; strong: true; lineHeight: 0.8 }
        RowLayout {
            Layout.alignment: Qt.AlignHCenter
            spacing: Theme.gapMedium
            Label { text: style.minutes; font.pixelSize: Theme.lockPosterSize; strong: true; color: Theme.c.primary; lineHeight: 0.8 }
            Label {
                visible: Config.clock12
                Layout.alignment: Qt.AlignBottom; Layout.bottomMargin: Theme.lockMargin
                text: I18n.t(style.hour < 12 ? "clock.am" : "clock.pm"); font.pixelSize: Theme.fontDisplay; color: Theme.c.primary
            }
        }
        Label { Layout.alignment: Qt.AlignHCenter; text: Clock.date; font.pixelSize: Theme.fontSub; color: Theme.c.text_dim }

        // ---- the song, if something is playing ----
        Rectangle {
            visible: Audio.player !== null && Audio.player.trackTitle !== ""
            Layout.alignment: Qt.AlignHCenter; Layout.topMargin: Theme.gapLarge
            implicitWidth: Theme.lockCardWidth; implicitHeight: Theme.lockCover + Theme.cardPadding * 2
            radius: Theme.radiusCard
            color: Qt.alpha(Theme.c.surface, Theme.surfaceAlpha("panels")); border.width: Theme.borderWidth; border.color: Theme.lineIsland
            RowLayout {
                anchors { fill: parent; margins: Theme.cardPadding }
                spacing: Theme.gapLarge
                Item {
                    implicitWidth: Theme.lockCover; implicitHeight: Theme.lockCover
                    Image { id: cover; anchors.fill: parent; source: Audio.player ? Audio.player.trackArtUrl : ""; fillMode: Image.PreserveAspectCrop; visible: false; asynchronous: true }
                    Rectangle { id: coverMask; anchors.fill: parent; radius: Theme.radiusControl; visible: false; layer.enabled: true }
                    MultiEffect { anchors.fill: parent; source: cover; maskEnabled: true; maskSource: coverMask; maskThresholdMin: 0.5; maskSpreadAtMin: 1.0; visible: cover.status === Image.Ready }
                    Label { anchors.centerIn: parent; visible: cover.status !== Image.Ready; text: "󰎆"; font.family: Theme.iconFont; font.pixelSize: Theme.iconSizeRow; color: Theme.c.primary }
                }
                ColumnLayout {
                    Layout.fillWidth: true; spacing: 0
                    Label { text: Audio.player ? Audio.player.trackTitle : ""; strong: true; elide: Text.ElideRight; Layout.fillWidth: true }
                    Note { text: Audio.player ? Audio.player.trackArtist : ""; elide: Text.ElideRight; Layout.fillWidth: true }
                }
                Bubble {
                    text: Audio.player && Audio.player.isPlaying ? "󰏤" : "󰐊"; inPanel: true
                    onClicked: if (Audio.player) Audio.player.togglePlaying()
                }
            }
        }
        Item { implicitHeight: Theme.gapLarge }
        PasswordBox { id: password; Layout.alignment: Qt.AlignHCenter }
    }
}
