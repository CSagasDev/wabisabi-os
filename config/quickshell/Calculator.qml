import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Hyprland
import qs.panels

// the calculator: a floating window at the center of the monitor with focus. It is built on open (LazyLoader) and freed on
// close, so it takes nothing while closed and its history (the last two accounts) is lost when closing.
// IPC (the key and Super+Shift+Q call it through scripts/wabi-calculator):
//   qs -p config/quickshell/shell.qml ipc call calculator toggle|open|close
Scope {
    id: calc
    property bool shown: false
    // the monitor with focus at the moment of opening; it stays that one until it closes (it does not follow the mouse)
    property var openScreen: null
    function open() {
        if (shown) return;
        openScreen = Quickshell.screens.find(x => Hyprland.focusedMonitor && x.name === Hyprland.focusedMonitor.name) || Quickshell.screens[0];
        shown = true;
    }
    function close() { shown = false }

    // when it closes, collect the JS garbage it left (otherwise the engine keeps it until it needs the memory)
    onShownChanged: if (!shown) collect.restart()
    Timer { id: collect; interval: 1000; onTriggered: gc() }

    IpcHandler {
        target: "calculator"
        function toggle(): void { calc.shown ? calc.close() : calc.open() }
        function open(): void { calc.open() }
        function close(): void { calc.close() }
        function isOpen(): bool { return calc.shown }          // for tests: opens nothing
    }

    LazyLoader {
        active: calc.shown
        PanelCalculator { openScreen: calc.openScreen; onDismissed: calc.close() }
    }
}
