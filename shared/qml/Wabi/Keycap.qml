import QtQuick

// a key, drawn as a key: for the hints ("[Enter] open")
Rectangle {
    property alias text: label.text
    implicitWidth: Math.max(implicitHeight, label.implicitWidth + Theme.controlMarginSmall)
    implicitHeight: Theme.keycapHeight
    radius: Theme.radiusControl / 2
    color: Theme.fillCard
    border.width: Theme.borderWidth; border.color: Theme.lineIsland
    Label { id: label; anchors.centerIn: parent; font.pixelSize: Theme.fontNote; color: Theme.c.text_dim }
}
