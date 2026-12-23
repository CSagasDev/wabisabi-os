import QtQuick
import QtQuick.Effects
import QtQuick.Layouts
import Wabi
import qs.lock
import qs.services

// a style of the lock screen in the Hub's gallery: the real screen, in small (with the wallpaper and the time),
// its name and "Try". A click on the picture chooses it; the one in use has the primary border and its mark.
ColumnLayout {
    id: t
    required property string style
    readonly property bool inUse: Config.lockStyle === style
    signal use()
    signal tryIt()
    spacing: Theme.gapSmall

    Item {
        id: frame
        implicitWidth: Theme.lockThumbWidth; implicitHeight: Theme.lockThumbHeight
        Item {
            anchors.fill: parent
            layer.enabled: true
            layer.effect: MultiEffect { maskEnabled: true; maskSource: roundMask; maskThresholdMin: 0.5; maskSpreadAtMin: 1.0 }
            LockSurface {
                width: 1920; height: 1080
                scale: frame.width / 1920; transformOrigin: Item.TopLeft
                style: t.style; thumbnail: true
            }
        }
        Rectangle { id: roundMask; anchors.fill: parent; radius: Theme.radiusCard; visible: false; layer.enabled: true }
        Rectangle {
            anchors.fill: parent; radius: Theme.radiusCard; color: "transparent"
            border.width: t.inUse ? Theme.ringWidth : Theme.borderWidth
            border.color: t.inUse ? Theme.c.primary : (area.containsMouse ? Theme.line : Theme.lineIsland)
        }
        Rectangle {
            visible: t.inUse
            anchors { top: parent.top; right: parent.right; margins: Theme.gapMedium }
            width: inUseLabel.implicitWidth + Theme.controlMarginSmall * 2; height: Theme.controlHeightSmall
            radius: height / 2; color: Theme.c.primary
            Label { id: inUseLabel; anchors.centerIn: parent; text: I18n.t("hub.lock.in_use"); color: Theme.c.on_primary; font.pixelSize: Theme.fontNote; strong: true }
        }
        Smile { visible: area.containsMouse; radius: Theme.radiusCard }
        MouseArea { id: area; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: t.use() }
    }
    RowLayout {
        Layout.preferredWidth: Theme.lockThumbWidth
        Label { text: I18n.t("hub.lock." + t.style); strong: true; Layout.fillWidth: true }
        Button { text: I18n.t("hub.lock.try"); onClicked: t.tryIt() }
    }
    Note {
        Layout.preferredWidth: Theme.lockThumbWidth
        text: I18n.t("hub.lock." + t.style + "_detail"); wrapMode: Text.WordWrap
    }
}
