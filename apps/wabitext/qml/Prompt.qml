import QtQuick
import QtQuick.Layouts
import Wabi

// asks in an island in the middle: a line to write (a path, a line number) or a choice (save the changes?).
//   ask(title, text, done)   done(value) → "" if it went well, or what went wrong (shown under the field)
//   choose(title, detail, [{text, run, active, danger}])
// Enter accepts · Esc cancels.
Item {
    id: pr
    anchors.fill: parent
    visible: false
    property string title: ""
    property string detail: ""
    property string error: ""
    property var done: null
    property var choices: []
    property var tr: (k, ...a) => k
    signal closed()
    function ask(title, text, done) {
        pr.title = title; pr.detail = ""; pr.error = ""; pr.done = done; pr.choices = [];
        field.text = text; visible = true; field.focusIt();
    }
    function choose(title, detail, choices) {
        pr.title = title; pr.detail = detail; pr.error = ""; pr.done = null; pr.choices = choices;
        visible = true; keys.forceActiveFocus();
    }
    function hide() { if (visible) { visible = false; closed() } }
    function accept() {
        const r = done ? done(field.text) : "";
        if (r) error = r; else hide();
    }

    Item { id: keys; Keys.onEscapePressed: pr.hide(); Keys.onReturnPressed: { const c = pr.choices.find(x => x.active); if (c) { pr.hide(); c.run() } } }
    Rectangle { anchors.fill: parent; color: Qt.alpha("black", 0.35); MouseArea { anchors.fill: parent; onPressed: pr.hide() } }
    Rectangle {
        anchors.centerIn: parent
        width: Theme.sealSize * 12
        height: col.implicitHeight + Theme.panelPadding * 2
        radius: Theme.radiusPanel
        color: Qt.alpha(Theme.c.surface, 0.98)
        border.width: Theme.borderWidth; border.color: Theme.lineIsland
        MouseArea { anchors.fill: parent }
        ColumnLayout {
            id: col
            anchors { left: parent.left; right: parent.right; top: parent.top; margins: Theme.panelPadding }
            spacing: Theme.gapLarge
            Label { text: pr.title; strong: true; font.pixelSize: Theme.fontSub }
            Label { visible: pr.detail !== ""; Layout.fillWidth: true; text: pr.detail; wrapMode: Text.WordWrap; color: Theme.c.text_dim }
            RowLayout {
                visible: pr.choices.length === 0
                Layout.fillWidth: true; spacing: Theme.gapMedium
                Label { text: Theme.promptSymbol; color: Theme.c.primary; strong: true; font.pixelSize: Theme.fontSub }
                SearchField {
                    id: field
                    Layout.fillWidth: true
                    icon: "󰏫"
                    onAccepted: pr.accept()
                    onEscaped: pr.hide()
                    onTextChanged: pr.error = ""
                }
            }
            Label { visible: pr.error !== ""; Layout.fillWidth: true; text: pr.error; color: Theme.fixedRed; wrapMode: Text.WordWrap }
            RowLayout {
                Layout.fillWidth: true
                spacing: Theme.gapSmall
                Row {
                    visible: pr.choices.length === 0
                    spacing: Theme.gapSmall
                    Keycap { text: "Enter" }
                    Note { anchors.verticalCenter: parent.verticalCenter; text: pr.tr("files.key.ok") + "   " }
                    Keycap { text: "Esc" }
                    Note { anchors.verticalCenter: parent.verticalCenter; text: pr.tr("files.key.cancel") }
                }
                Item { Layout.fillWidth: true }
                Repeater {
                    model: pr.choices
                    Button {
                        required property var modelData
                        text: modelData.text; active: !!modelData.active; danger: !!modelData.danger
                        onClicked: { pr.hide(); modelData.run() }
                    }
                }
            }
        }
    }
}
