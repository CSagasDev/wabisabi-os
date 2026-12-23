pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io

// Wifi for the bar bubble: the same script as eww (nmcli monitor + every 30 s), one JSON line per change.
// The list of networks is read by the wifi panel only while it is open.
Singleton {
    id: network
    property var info: ({ icon: "󰤯", text: "" })
    readonly property string icon: info.icon || "󰤯"
    Process {
        running: true
        command: [System.script("wabi-bar"), "wifi"]
        stdout: SplitParser { onRead: l => { try { network.info = JSON.parse(l) } catch (e) {} } }
    }
}
