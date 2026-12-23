import QtQuick
import QtQuick.Layouts
import Wabi
import qs.services

// a style of FORM in the Hub's gallery, drawn in small with the colors in use: an island with workspace marks, a button
// and a panel corner, with that style's corners, borders and see-through (its own values: the Theme can only hold the
// chosen one). A click chooses it.
ColumnLayout {
    id: card
    required property string name
    readonly property bool inUse: Theme.styleName === name
    signal chosen()
    // what the base style looks like, in small (one made by the user is drawn like it, for now)
    readonly property var look: ({ radius: 8, border: 1, fill: 0.75, round: 1, line: Theme.lineIsland })
    spacing: Theme.gapSmall

    Rectangle {
        id: frame
        implicitWidth: Theme.lockThumbWidth / 2 + Theme.sealSize; implicitHeight: Theme.lockThumbHeight / 2 + Theme.gapLarge * 2
        radius: Theme.radiusCard; clip: true
        gradient: Gradient {          // a stand-in for the wallpaper
            GradientStop { position: 0; color: Qt.darker(Theme.c.primary, 2.2) }
            GradientStop { position: 1; color: Qt.darker(Theme.c.secondary || Theme.c.primary, 3.2) }
        }
        border.width: card.inUse ? Theme.ringWidth : Theme.borderWidth
        border.color: card.inUse ? Theme.c.primary : (area.containsMouse ? Theme.line : Theme.lineIsland)
        Rectangle {                   // an island of the bar: CL + marks
            x: Theme.gapMedium; y: Theme.gapMedium
            width: parent.width - Theme.gapMedium * 2; height: Theme.bubble
            radius: card.look.radius * 1.5; color: Qt.alpha(Theme.c.surface, card.look.fill)
            border.width: card.look.border; border.color: card.look.line
            Row {
                anchors.centerIn: parent; spacing: Theme.gapSmall
                Rectangle { width: Theme.wsPillWidth; height: Theme.wsPillHeight; radius: height / 2 * card.look.round; color: Theme.c.primary }
                Repeater { model: 3; Rectangle { width: Theme.wsDot; height: Theme.wsDot; radius: width / 2 * card.look.round; color: Theme.c.text; anchors.verticalCenter: parent.verticalCenter } }
            }
        }
        Rectangle {                   // a panel corner with a button and a smile
            x: Theme.gapMedium; y: Theme.bubble + Theme.gapMedium * 2
            width: parent.width * 0.62; height: parent.height - y - Theme.gapMedium
            radius: card.look.radius * 1.5; color: Qt.alpha(Theme.c.surface, card.look.fill)
            border.width: card.look.border; border.color: card.look.line
            Rectangle {
                x: Theme.gapMedium; y: Theme.gapMedium
                width: parent.width - Theme.gapMedium * 2; height: Theme.controlHeightSmall
                radius: card.look.radius; color: Theme.fillSelected
                border.width: card.look.border; border.color: Qt.alpha(Theme.c.primary, 0.6)
            }
        }
        Rectangle {                   // "in use"
            visible: card.inUse
            anchors { right: parent.right; bottom: parent.bottom; margins: Theme.gapMedium }
            width: inUseLabel.implicitWidth + Theme.controlMarginSmall * 2; height: Theme.controlHeightSmall
            radius: height / 2 * Theme.round; color: Theme.c.primary
            Label { id: inUseLabel; anchors.centerIn: parent; text: I18n.t("hub.lock.in_use"); color: Theme.c.on_primary; font.pixelSize: Theme.fontNote; strong: true }
        }
        Smile { visible: area.containsMouse; radius: Theme.radiusCard }
        MouseArea { id: area; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: card.chosen() }
    }
    Label { text: I18n.t("hub.style." + card.name); strong: card.inUse; color: card.inUse ? Theme.c.primary : Theme.c.text }
    Note { Layout.preferredWidth: frame.implicitWidth; text: I18n.t("hub.style." + card.name + "_detail"); wrapMode: Text.WordWrap }
}
