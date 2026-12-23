import QtQuick
import Quickshell
import Quickshell.Io
import qs.hub

// Wabi Hub (Settings): a normal window of the desktop where everything is chosen. Built when it opens and freed when
// it closes (LazyLoader), like the panels. Opened from the menu (Settings), with scripts/wabi-hub or by IPC:
// Two sides in the same window: "personal" (Personalize: theme, transparency, bar, lock style) and "system" (Settings:
// displays, sound, network, security, region…). Open a side, or a page (its side comes with it):
//   qs -p config/quickshell/shell.qml ipc call hub open personal      (· system · or a page: glass, datetime…)
Scope {
    id: hub
    property bool shown: false
    property string mode: "personal"
    property string page: "wallpaper"
    property bool fromMenu: false           // opened from the menu (Personalize, Settings): Esc goes back to it
    readonly property var personal: ["wallpaper", "theme", "glass", "cursor", "bar", "lockstyle"]
    function open(what) {
        if (what === "personal" || what === "system") { mode = what; page = what === "personal" ? "wallpaper" : "network" }
        else if (what) { page = what; mode = personal.indexOf(what) >= 0 ? "personal" : "system" }
        shown = true;
    }
    function close() { shown = false }

    onShownChanged: if (!shown) collect.restart()
    Timer { id: collect; interval: 1000; onTriggered: gc() }

    IpcHandler {
        target: "hub"
        function toggle(): void { if (hub.shown) hub.close(); else { hub.fromMenu = false; hub.open("") } }
        function open(page: string): void { hub.fromMenu = false; hub.open(page) }
        function openFromMenu(page: string): void { hub.fromMenu = true; hub.open(page) }
        function close(): void { hub.close() }
        function isOpen(): bool { return hub.shown }          // for tests: opens nothing
    }

    LazyLoader {
        active: hub.shown
        HubWindow {
            mode: hub.mode; page: hub.page; fromMenu: hub.fromMenu
            onPageChosen: p => hub.page = p
            onModeChosen: m => hub.open(m)
            onDismissed: hub.close()
        }
    }
}
