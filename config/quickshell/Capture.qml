import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Hyprland
import qs.panels

// the capture bar (Capture in the menu, scripts/wabi-capture): at the bottom of the monitor with focus, what to take
// (a region, a window, the screen), photo or video and its options. Built when it opens and freed when it closes.
//   qs -p config/quickshell/shell.qml ipc call capture toggle
Scope {
    id: capture
    property bool shown: false
    property var openScreen: null
    function open() {
        if (!shown) openScreen = Quickshell.screens.find(x => Hyprland.focusedMonitor && x.name === Hyprland.focusedMonitor.name) || Quickshell.screens[0];
        shown = true;
    }
    function close() { shown = false }

    onShownChanged: if (!shown) collect.restart()
    Timer { id: collect; interval: 1000; onTriggered: gc() }

    IpcHandler {
        target: "capture"
        function toggle(): void { capture.shown ? capture.close() : capture.open() }
        function close(): void { capture.close() }
        function isOpen(): bool { return capture.shown }
    }

    LazyLoader {
        active: capture.shown
        PanelCapture { openScreen: capture.openScreen; onDismissed: capture.close() }
    }
}
