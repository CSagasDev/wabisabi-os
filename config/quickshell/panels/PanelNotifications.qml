import QtQuick
import Wabi
import QtQuick.Layouts
import qs.components
import qs.services

// notifications: the list (grows with them), unread, Do Not Disturb and Clear all.
// While it is open no popups show (they would be behind the panel): Notifications keeps the count.
PanelFrame {
    Component.onCompleted: Notifications.openPanels++
    Component.onDestruction: Notifications.openPanels--
    RowLayout {
        Layout.fillWidth: true
        Heading { icon: "󰂚"; text: I18n.t("notifications.title"); Layout.fillWidth: true }
        Label { text: Notifications.unread > 0 ? I18n.t("notifications.unread", Notifications.unread) : ""; color: Theme.c.primary }
    }
    RowLayout {
        spacing: Theme.gap
        Button { text: "󰂛  " + I18n.t("notifications.dnd"); active: Notifications.dnd; onClicked: Notifications.dnd = !Notifications.dnd }
        Button { text: "󰆴  " + I18n.t("notifications.clear_all"); onClicked: Notifications.clear() }
    }
    Detail { visible: Notifications.list.length === 0; text: I18n.t("notifications.none"); Layout.topMargin: Theme.gap }
    Repeater {
        model: Notifications.list
        Card { required property var modelData; required property int index; notif: modelData; Layout.fillWidth: true
               cascade: Math.min(index, 6) * Theme.timeFade / 6 }
    }
}
