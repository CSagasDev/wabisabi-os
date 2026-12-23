pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io

// the wallpaper in use: the file config/wabi/current-wallpaper points to. Its picture shows in the Hub, the lock, the
// power screen and the welcome; scripts/wabi-wallpaper tells (IPC "wallpaper") when it changes, so they all follow
// (the link keeps its name, so an Image pointed at it would not reload by itself).
Singleton {
    id: wall
    property string path: ""
    readonly property string url: path !== "" ? "file://" + path : ""
    function read() { ask.running = true }
    Process {
        id: ask
        running: true
        command: ["readlink", "-f", System.state + "/current-wallpaper"]
        stdout: StdioCollector { onStreamFinished: wall.path = text.trim() }
    }
    IpcHandler {
        target: "wallpaper"
        function changed(): void { wall.read() }
        function current(): string { return wall.path }       // for tests
    }
}
