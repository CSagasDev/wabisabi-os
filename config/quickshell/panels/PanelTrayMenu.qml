import QtQuick
import Wabi
import QtQuick.Layouts
import Quickshell
import qs.components
import qs.services

// menu of a tray icon (right click), with our style and inside the panel: the menu the app
// publishes (DBusMenu) is read with QsMenuOpener. A submenu opens in the same panel, with ‹ to go back.
PanelFrame {
    id: pMenu
    required property var trayItem          // the tray icon (SystemTrayItem)
    property var stack: []                  // open submenus, from the first to the current
    readonly property var current: stack.length ? stack[stack.length - 1] : (trayItem ? trayItem.menu : null)

    QsMenuOpener { id: opener; menu: pMenu.current }

    RowLayout {
        Layout.fillWidth: true; spacing: Theme.gap
        Bubble { visible: pMenu.stack.length > 0; text: "󰅁"; size: Theme.iconSize; inPanel: true; onClicked: pMenu.stack = pMenu.stack.slice(0, -1) }
        Title {
            Layout.fillWidth: true; elide: Text.ElideRight
            text: pMenu.stack.length ? pMenu.stack[pMenu.stack.length - 1].text
                : (pMenu.trayItem ? (pMenu.trayItem.tooltipTitle || pMenu.trayItem.title || pMenu.trayItem.id) : "")
        }
    }
    ColumnLayout {
        Layout.fillWidth: true; spacing: 0
        Repeater {
            model: opener.children
            MenuEntry {
                required property var modelData
                text: modelData.text.replace(/_(?=[^_])/g, "")     // "_Open" → "Open" (GTK access key)
                image: modelData.icon || ""
                separator: modelData.isSeparator
                isEnabled: modelData.enabled
                markKind: modelData.buttonType === QsMenuButtonType.CheckBox ? 1 : (modelData.buttonType === QsMenuButtonType.RadioButton ? 2 : 0)
                checked: modelData.checkState === Qt.Checked
                hasSubmenu: modelData.hasChildren
                onClicked: {
                    if (modelData.hasChildren) { pMenu.stack = pMenu.stack.concat([modelData]); return }
                    modelData.triggered();
                    pMenu.host.closePanel();
                }
            }
        }
    }
    Detail { visible: opener.children.values.length === 0; text: I18n.t("tray.no_menu") }
}
