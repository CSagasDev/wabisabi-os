import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Hyprland
import qs.panels

// the menu (CL in the bar, Super+M) and the app launcher (Super+Space): one window, on the monitor with focus, that
// changes between the two. Built when it opens and freed when it closes. scripts/wabi-menu and wabi-launcher use it
// (and fall back to rofi without the desktop).
//   qs -p config/quickshell/shell.qml ipc call launcher menu ""      (or a submenu: "install", "learn")
//   qs -p config/quickshell/shell.qml ipc call launcher apps          (· wallpapers · clipboard)
Scope {
    id: launcher
    property bool shown: false
    property string mode: "menu"          // "menu" · "apps" · "wallpapers" · "clipboard"
    property string place: ""             // the submenu, in the menu
    property string startAt: ""           // the row to land on: its number, or a piece of its action (back from the Hub)
    property var openScreen: null
    function open(m, p, at) {
        mode = m; place = p || ""; startAt = at || "";
        if (!shown) openScreen = Quickshell.screens.find(x => Hyprland.focusedMonitor && x.name === Hyprland.focusedMonitor.name) || Quickshell.screens[0];
        shown = true;
    }
    function close() { shown = false }

    onShownChanged: if (!shown) collect.restart()
    Timer { id: collect; interval: 1000; onTriggered: gc() }

    IpcHandler {
        target: "launcher"
        // the same key again closes it (the menu's key closes the menu; Super+Space while in the menu shows the apps)
        function menu(place: string): void { launcher.shown && launcher.mode === "menu" && !place ? launcher.close() : launcher.open("menu", place) }
        function menuAt(place: string, row: string): void { launcher.open("menu", place, row) }
        function apps(): void { launcher.shown && launcher.mode === "apps" ? launcher.close() : launcher.open("apps", "") }
        function clipboard(): void { launcher.shown && launcher.mode === "clipboard" ? launcher.close() : launcher.open("clipboard", "") }
        function wallpapers(): void { launcher.shown && launcher.mode === "wallpapers" ? launcher.close() : launcher.open("wallpapers", "") }
        function close(): void { launcher.close() }
        function isOpen(): bool { return launcher.shown }
    }

    LazyLoader {
        active: launcher.shown
        PanelLauncher {
            openScreen: launcher.openScreen
            mode: launcher.mode; place: launcher.place; startAt: launcher.startAt
            onModeChosen: (m, p) => { launcher.mode = m; launcher.place = p }
            onDismissed: launcher.close()
        }
    }
}
