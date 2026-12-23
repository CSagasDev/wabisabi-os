import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Hyprland
import qs.panels
import qs.services

// the welcome (the first time Wabi starts, and from Learn in the menu, scripts/wabi-welcome): the whole monitor with
// focus, the wallpaper blurred, a greeting and the first steps. Built when it opens and freed when it closes.
//   qs -p config/quickshell/shell.qml ipc call welcome open      (· toggle · close)
Scope {
    id: welcome
    property bool shown: false
    // a step opens the carousel or the Hub: the welcome steps aside while it is open and comes back when it closes,
    // on the same step (shell.qml gives it the launcher and the Hub to watch)
    property var launcher: null
    property var hub: null
    property bool away: false
    property int lastStep: -1                // nothing marked the first time; back from a step, that one
    property bool sawOpen: false
    property int waited: 0
    function step(i, command) {
        lastStep = i; away = true; sawOpen = false; waited = 0;
        System.run(command);
        watch.start();
    }
    Timer {
        id: watch
        interval: 400; repeat: true
        onTriggered: {
            const open = (welcome.launcher && welcome.launcher.shown) || (welcome.hub && welcome.hub.shown);
            if (open) welcome.sawOpen = true;
            welcome.waited += interval;
            // closed again (or nothing opened after a few seconds): back
            if ((welcome.sawOpen && !open) || (!welcome.sawOpen && welcome.waited > 5000)) { welcome.away = false; stop() }
        }
    }
    property var openScreen: null
    function open() {
        lastStep = -1;
        if (!shown) openScreen = Quickshell.screens.find(x => Hyprland.focusedMonitor && x.name === Hyprland.focusedMonitor.name) || Quickshell.screens[0];
        shown = true;
    }
    function close() { shown = false; away = false; watch.stop() }

    onShownChanged: if (!shown) collect.restart()
    Timer { id: collect; interval: 1000; onTriggered: gc() }

    IpcHandler {
        target: "welcome"
        function open(): void { welcome.open() }
        function toggle(): void { welcome.shown ? welcome.close() : welcome.open() }
        function close(): void { welcome.close() }
        function isOpen(): bool { return welcome.shown }
    }

    LazyLoader {
        active: welcome.shown && !welcome.away
        PanelWelcome {
            openScreen: welcome.openScreen
            current: welcome.lastStep
            onDismissed: welcome.close()
            onStepChosen: (i, command) => welcome.step(i, command)
        }
    }
}
