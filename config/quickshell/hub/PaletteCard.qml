import QtQuick
import QtQuick.Layouts
import Wabi
import qs.services

// a palette in the Hub's gallery: its name and its colors (the wallpaper's for "wallpaper"); a click chooses it
Rectangle {
    id: card
    required property string name
    required property var colors              // { primary, secondary, tertiary, surface, text, … }
    readonly property bool inUse: Theme.paletteName === name
    signal chosen()
    implicitWidth: Theme.lockThumbWidth / 2 + Theme.sealSize; implicitHeight: col.implicitHeight + Theme.cardPadding * 2
    radius: Theme.radiusCard
    color: card.colors.surface || Theme.c.surface
    border.width: card.inUse ? Theme.ringWidth : Theme.borderWidth
    border.color: card.inUse ? Theme.c.primary : (area.containsMouse ? Theme.line : Theme.lineIsland)
    ColumnLayout {
        id: col
        anchors { left: parent.left; right: parent.right; top: parent.top; margins: Theme.cardPadding }
        spacing: Theme.gapMedium
        Row {
            spacing: Theme.gapSmall
            Repeater {
                model: ["primary", "secondary", "tertiary", "container_high", "text"]
                Rectangle {
                    required property string modelData
                    width: Theme.swatch; height: Theme.swatch; radius: Theme.swatch / 2 * Theme.round
                    color: card.colors[modelData] || "transparent"
                    border.width: Theme.borderWidth; border.color: Qt.alpha(card.colors.text || Theme.c.text, 0.2)
                }
            }
        }
        RowLayout {
            Layout.fillWidth: true
            Label { text: I18n.t("hub.palette." + card.name); strong: true; color: card.colors.primary || Theme.c.primary; Layout.fillWidth: true; elide: Text.ElideRight }
            Label { visible: card.inUse; text: "●"; color: card.colors.primary || Theme.c.primary }
        }
    }
    Smile { visible: area.containsMouse; radius: Theme.radiusCard; tint: card.colors.primary || Theme.c.primary }
    MouseArea { id: area; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: card.chosen() }
}
