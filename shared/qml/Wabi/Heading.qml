import QtQuick
import QtQuick.Layouts

// the title of a panel with its icon in a tinted square (the menu's flavor): "[󰕾] Sound"
RowLayout {
    property string icon: ""
    property alias text: title.text
    spacing: Theme.gapMedium
    Rectangle {
        visible: parent.icon !== ""
        implicitWidth: Theme.launcherTile; implicitHeight: Theme.launcherTile
        radius: Theme.radiusControl; color: Qt.alpha(Theme.c.primary, 0.22)
        Centered { box: parent; text: parent.parent.icon; font.family: Theme.iconFont; font.pixelSize: Theme.iconSizeRow; color: Theme.c.primary }
    }
    Title { id: title; Layout.fillWidth: true }
}
