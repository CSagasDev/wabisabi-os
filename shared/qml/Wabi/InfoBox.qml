import QtQuick
import QtQuick.Layouts

// data box inside a panel (connected network, battery, now playing): card tone, thin border and 12 of
// margin; what is inside goes in a column. Even height.
Rectangle {
    id: cu
    default property alias contents: colC.data
    property int spacing: Theme.gap
    Layout.fillWidth: true
    implicitHeight: Math.ceil((colC.implicitHeight + 2 * Theme.cardPadding) / 2) * 2
    radius: Theme.radiusCard
    color: Theme.fillCard; border.width: Theme.borderWidth; border.color: Theme.lineCard
    ColumnLayout {
        id: colC
        anchors { left: parent.left; right: parent.right; top: parent.top; margins: Theme.cardPadding }
        spacing: cu.spacing
    }
}
