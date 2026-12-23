import QtQuick
import Wabi
import qs.services

// the lock screen of one monitor, in the chosen style (Config.lockStyle: serene · poster). It does not lock nor check
// anything by itself: it shows, and says "submitted" with what was typed (or "" without a password, on Enter).
Item {
    id: surface
    property string style: Config.lockStyle
    property string message: ""
    property bool error: false
    property bool thumbnail: false        // the Hub's gallery: it only shows (no focus, no input)
    readonly property bool needsPassword: Config.lockMode !== "no-password"
    signal submitted(string password)
    focus: !thumbnail
    enabled: !thumbnail
    Keys.onReturnPressed: if (!needsPassword) surface.submitted("")
    Keys.onEnterPressed: if (!needsPassword) surface.submitted("")

    LockBackground { anchors.fill: parent; detail: surface.thumbnail ? 0.25 : 1 }
    Loader {
        id: loader
        anchors.fill: parent
        sourceComponent: surface.style === "poster" ? poster : serene
        onLoaded: if (surface.needsPassword && !surface.thumbnail) item.box.focusIt()
    }
    Component { id: serene; LockSerene {} }
    Component { id: poster; LockPoster {} }
    Binding { when: loader.item !== null; target: loader.item ? loader.item.box : null; property: "needsPassword"; value: surface.needsPassword }
    Binding { when: loader.item !== null; target: loader.item ? loader.item.box : null; property: "message"; value: surface.message }
    Binding { when: loader.item !== null; target: loader.item ? loader.item.box : null; property: "error"; value: surface.error }
    Connections {
        target: loader.item ? loader.item.box : null
        function onSubmitted(password) { surface.submitted(password) }
    }
}
