import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Hyprland
import Quickshell.Wayland
import Wabi
import qs.lock
import qs.services

// the lock screen. For now only its PREVIEW: the same screen, on the monitor with focus, that locks nothing and does
// not check the password (Esc, or Enter, to leave). The real lock (Wayland session lock + PAM) comes in A3b, tested in
// Wabi or a virtual machine: locking the session inside another desktop could leave the user out of it. Until then the
// real lock is still hyprlock (scripts/wabi-lock).
//   qs -p config/quickshell/shell.qml ipc call lock preview poster      ("" = the chosen style)
Scope {
    id: lock
    property bool previewing: false
    property string previewStyle: ""
    property var openScreen: null
    function preview(style) {
        previewStyle = style;
        openScreen = Quickshell.screens.find(x => Hyprland.focusedMonitor && x.name === Hyprland.focusedMonitor.name) || Quickshell.screens[0];
        previewing = true;
    }

    onPreviewingChanged: if (!previewing) collect.restart()
    Timer { id: collect; interval: 1000; onTriggered: gc() }

    IpcHandler {
        target: "lock"
        function preview(style: string): void { lock.preview(style) }
        function close(): void { lock.previewing = false }
        function isOpen(): bool { return lock.previewing }
    }

    LazyLoader {
        active: lock.previewing
        PanelWindow {
            screen: lock.openScreen
            anchors { top: true; bottom: true; left: true; right: true }
            exclusionMode: ExclusionMode.Ignore
            color: Theme.c.surface
            WlrLayershell.namespace: "wabi-lock-preview"
            WlrLayershell.layer: WlrLayer.Overlay
            WlrLayershell.keyboardFocus: WlrKeyboardFocus.Exclusive

            LockSurface {
                anchors.fill: parent
                style: lock.previewStyle !== "" ? lock.previewStyle : Config.lockStyle
                onSubmitted: lock.previewing = false
                Keys.onEscapePressed: lock.previewing = false
            }
            // a clear mark that this is only a preview
            Rectangle {
                anchors { top: parent.top; horizontalCenter: parent.horizontalCenter; topMargin: Theme.lockMargin }
                height: Theme.controlHeight; width: banner.implicitWidth + Theme.controlMargin * 2
                radius: height / 2
                color: Qt.alpha(Theme.c.surface, Theme.surfaceAlpha("panels")); border.width: Theme.borderWidth; border.color: Theme.amber
                Label { id: banner; anchors.centerIn: parent; text: I18n.t("lock.preview_banner"); color: Theme.amber }
                // ways out that do not need the keyboard: a click on this mark, or a minute
                MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: lock.previewing = false }
            }
            Timer { running: true; interval: 60000; onTriggered: lock.previewing = false }
        }
    }
}
