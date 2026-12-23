import QtQuick

// a text field (a search by default): its icon, the text and a hint while empty. "text" is what was typed; accepted() on Enter.
Rectangle {
    id: field
    property alias text: input.text
    property string hint: ""
    property string icon: "󰍉"
    property bool password: false      // dots instead of the letters
    signal accepted()
    // the keys a list under the field needs (the field keeps the others): ↑ ↓, Esc, ← with nothing written,
    // → at the end of the text. Backspace only erases (one too many while clearing a search must not close anything)
    signal moved(int step)
    signal escaped()
    property bool passEscape: false          // true: after escaped(), Esc goes on up (in the Hub: back to the list)
    signal backAtStart()
    signal forwardAtEnd()
    signal deleteAtEnd()                     // Supr with nothing after the cursor (the menu's history: forget that row)
    function focusIt() { input.forceActiveFocus() }
    function clear() { input.text = "" }
    function select(from, to) { input.select(from, to) }      // e.g. a name up to its extension, ready to type over
    implicitHeight: Theme.searchHeight
    radius: Theme.radiusControl
    color: input.activeFocus ? Theme.fillHover : Theme.fill
    border.width: Theme.borderWidth; border.color: input.activeFocus ? Theme.lineSelected : Theme.lineIsland
    Label {
        id: glass
        x: Theme.controlMarginSmall; anchors.verticalCenter: parent.verticalCenter
        text: field.icon; color: Theme.c.text_dim; font.family: Theme.iconFont; font.pixelSize: Theme.iconSize
    }
    TextInput {
        id: input
        anchors { left: glass.right; leftMargin: Theme.gapMedium; right: parent.right; rightMargin: Theme.controlMarginSmall; verticalCenter: parent.verticalCenter }
        color: Theme.c.text; selectionColor: Theme.fillSelected
        echoMode: field.password ? TextInput.Password : TextInput.Normal
        font.family: Theme.fontFamily; font.pixelSize: Theme.fontText
        renderType: Text.NativeRendering; clip: true
        onAccepted: field.accepted()
        Keys.onPressed: e => {
            if (e.key === Qt.Key_Up) { field.moved(-1); e.accepted = true }
            else if (e.key === Qt.Key_Down) { field.moved(1); e.accepted = true }
            else if (e.key === Qt.Key_Escape) { field.escaped(); e.accepted = !field.passEscape }
            else if (e.key === Qt.Key_Left && input.text === "") { field.backAtStart(); e.accepted = true }
            else if (e.key === Qt.Key_Right && input.cursorPosition === input.text.length) { field.forwardAtEnd(); e.accepted = true }
            else if (e.key === Qt.Key_Delete && input.cursorPosition === input.text.length) { field.deleteAtEnd(); e.accepted = true }
        }
        Label { visible: input.text === ""; text: field.hint; color: Theme.c.text_dim; anchors.verticalCenter: parent.verticalCenter }
    }
}
