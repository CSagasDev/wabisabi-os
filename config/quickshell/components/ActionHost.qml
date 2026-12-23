import QtQuick
import Quickshell.Io

// what the bar is for its panels, outside the bar (the Hub's pages): it runs an action (a script) and keeps the last line
// it said, so the view can show it as its message
Item {
    id: h
    property string message: ""
    function run(args) { proc.running = false; proc.command = args; proc.running = true }
    Process { id: proc; stdout: SplitParser { onRead: l => h.message = l } }
}
