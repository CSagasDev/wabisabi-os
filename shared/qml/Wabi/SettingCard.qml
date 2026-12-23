import QtQuick
import QtQuick.Layouts

// a card of the Hub: a title (and a line that explains it) over its rows. Neutral fill and a 1 px border.
Rectangle {
    id: card
    property string title: ""
    property string detail: ""
    default property alias rows: col.data
    Layout.fillWidth: true
    implicitHeight: col.implicitHeight + Theme.cardPadding * 2
    radius: Theme.radiusCard
    color: Theme.fillCard
    border.width: Theme.borderWidth; border.color: Theme.lineIsland
    ColumnLayout {
        id: col
        anchors { left: parent.left; right: parent.right; top: parent.top; margins: Theme.cardPadding }
        spacing: Theme.gapSmall
        Label { visible: card.title !== ""; text: card.title; strong: true; font.pixelSize: Theme.fontSub }
        Detail { visible: card.detail !== ""; text: card.detail; Layout.fillWidth: true; Layout.bottomMargin: Theme.gapSmall }
    }
}
