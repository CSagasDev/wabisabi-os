import QtQuick
import QtQuick.Layouts
import Wabi

// asks for a name (new folder, new file, rename): an island in the middle, the field with the name chosen up to its
// extension (rename "foto.jpg" types over "foto"), and what is wrong with it under the field. Enter · Esc.
Item {
    id: an
    anchors.fill: parent
    visible: false
    property string title: ""
    property string error: ""
    property var done: null                  // function(name): "" if it went well, or what went wrong
    property var tr: k => k                  // the texts (main.qml gives its t())
    signal closed()
    function ask(title, name, done) {
        an.title = title; an.error = ""; an.done = done;
        field.text = name;
        visible = true;
        field.focusIt();
        Qt.callLater(() => { const dot = name.lastIndexOf("."); field.select(0, dot > 0 ? dot : name.length) });
    }
    function hide() { if (visible) { visible = false; closed() } }
    function accept() {
        const name = field.text.trim();
        if (name === "") { error = "empty_name"; return }
        if (name.indexOf("/") >= 0) { error = "slash"; return }
        const r = done ? done(name) : "";
        if (r) error = r; else hide();
    }

    Rectangle { anchors.fill: parent; color: Qt.alpha("black", 0.35); MouseArea { anchors.fill: parent; onPressed: an.hide() } }
    Rectangle {
        anchors.centerIn: parent
        width: Theme.sealSize * 11
        height: col.implicitHeight + Theme.panelPadding * 2
        radius: Theme.radiusPanel
        color: Qt.alpha(Theme.c.surface, 0.98)
        border.width: Theme.borderWidth; border.color: Theme.lineIsland
        MouseArea { anchors.fill: parent }
        ColumnLayout {
            id: col
            anchors { left: parent.left; right: parent.right; top: parent.top; margins: Theme.panelPadding }
            spacing: Theme.gapLarge
            Label { text: an.title; strong: true; font.pixelSize: Theme.fontSub }
            RowLayout {
                Layout.fillWidth: true; spacing: Theme.gapMedium
                Label { text: Theme.promptSymbol; color: Theme.c.primary; strong: true; font.pixelSize: Theme.fontSub }
                SearchField {
                    id: field
                    Layout.fillWidth: true
                    icon: "󰏫"
                    onAccepted: an.accept()
                    onEscaped: an.hide()
                    onTextChanged: an.error = ""
                }
            }
            Label { visible: an.error !== ""; text: an.error !== "" ? an.tr("files.err." + an.error) : ""; color: Theme.fixedRed }
            Row {
                Layout.alignment: Qt.AlignRight
                spacing: Theme.gapSmall
                Keycap { text: "Enter" }
                Note { anchors.verticalCenter: parent.verticalCenter; text: an.tr("files.key.ok") + "   " }
                Keycap { text: "Esc" }
                Note { anchors.verticalCenter: parent.verticalCenter; text: an.tr("files.key.cancel") }
            }
        }
    }
}
