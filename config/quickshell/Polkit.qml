import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Hyprland
import Quickshell.Services.Polkit
import qs.panels
import qs.services

// the password window for administrator things (polkit): an app asks for a permission (mount a disk, change something
// of the system…) and this asks for your password. The agent registers only in Wabi's session: in the test box
// Omarchy's agent already answers for the session (only one can), so there is a preview instead:
//   qs -p config/quickshell/shell.qml ipc call polkit preview
Scope {
    id: pk
    property bool previewing: false
    property var openScreen: null
    readonly property var agent: agentLoader.item
    readonly property bool asking: !!agent && agent.isActive && !!agent.flow
    function screenNow() {
        return Quickshell.screens.find(x => Hyprland.focusedMonitor && x.name === Hyprland.focusedMonitor.name) || Quickshell.screens[0];
    }
    onAskingChanged: if (asking) openScreen = screenNow()

    LazyLoader {
        id: agentLoader
        active: !System.test
        PolkitAgent {}
    }

    // the preview: a pretend request, the same window (nothing is asked to polkit)
    QtObject {
        id: fake
        property string message: I18n.t("polkit.preview_message")
        property string actionId: "org.freedesktop.udisks2.filesystem-mount-system"
        property string inputPrompt: "Password: "
        property bool responseVisible: false
        property bool isResponseRequired: true
        property bool failed: false
        property string supplementaryMessage: ""
        property bool supplementaryIsError: false
        function submit(v) { failed = false; if (v === "wabi") pk.previewing = false; else Qt.callLater(() => failed = true) }
        function cancelAuthenticationRequest() { pk.previewing = false }
    }

    IpcHandler {
        target: "polkit"
        function preview(): void { fake.failed = false; pk.openScreen = pk.screenNow(); pk.previewing = true }
        function close(): void { pk.previewing = false }
        function isOpen(): bool { return pk.previewing || pk.asking }
        function isRegistered(): bool { return !!pk.agent && pk.agent.isRegistered }      // for tests
    }

    LazyLoader {
        active: pk.asking || pk.previewing
        PanelPolkit {
            openScreen: pk.openScreen
            flow: pk.asking ? pk.agent.flow : fake
            preview: !pk.asking
        }
    }
}
