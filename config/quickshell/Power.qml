import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Hyprland
import qs.panels

// the power screen (⏻ in the bar, Power in the menu, scripts/wabi-powermenu): the whole monitor with focus, the wallpaper
// blurred, the farewell and the buttons. Built when it opens and freed when it closes.
//   qs -p config/quickshell/shell.qml ipc call power toggle      (· openFromMenu · close)
Scope {
    id: power
    property bool shown: false
    property bool fromMenu: false          // opened from the menu: Esc goes back to it
    property var openScreen: null
    function open(menu) {
        fromMenu = menu;
        if (!shown) openScreen = Quickshell.screens.find(x => Hyprland.focusedMonitor && x.name === Hyprland.focusedMonitor.name) || Quickshell.screens[0];
        shown = true;
    }
    function close() { shown = false }

    onShownChanged: if (!shown) collect.restart()
    Timer { id: collect; interval: 1000; onTriggered: gc() }

    IpcHandler {
        target: "power"
        function toggle(): void { power.shown ? power.close() : power.open(false) }
        function openFromMenu(): void { power.open(true) }
        function close(): void { power.close() }
        function isOpen(): bool { return power.shown }
    }

    LazyLoader {
        active: power.shown
        PanelPower {
            openScreen: power.openScreen
            fromMenu: power.fromMenu
            onDismissed: power.close()
        }
    }
}
