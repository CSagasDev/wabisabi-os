// Wabi Text · the text editor of Wabi, with the desktop's flavor (module Wabi: theme, pieces, the smile).
// On top: the seal, the file's name (● when it has changes) and its folder, and the buttons. Under them, while
// searching, the prompt to find and replace. Then the text, with its line numbers (when lines are not wrapped) and the
// current line marked; at the bottom where the cursor is, how many words, and the file's line ends.
// Keys: Ctrl+S save · Ctrl+Shift+S save as · Ctrl+O open · Ctrl+N new window · Ctrl+F find (Enter next, Shift+Enter
// back) · Ctrl+H replace · Ctrl+G go to a line · Alt+Z wrap lines · Ctrl + / − / 0 letter size · Ctrl+Z / Ctrl+Shift+Z.
// Closing with changes asks first. If the file changes outside and there is nothing unsaved here, it is read again.
// wabitext [FILE] (a file that does not exist yet is created on saving) · --screenshot FILE.png: draws it and quits.
import QtQuick
import QtQuick.Layouts
import QtQuick.Window
import QtCore
import Wabi
import wabi.text

Window {
    id: win
    width: 1000; height: 760
    visible: true
    title: (modified ? "● " : "") + name + " — " + t("text.title")
    color: Theme.c.surface

    Rectangle { anchors.fill: parent; color: Theme.c.surface }

    // ---- the shared theme and the texts ----
    ThemeFiles { id: themeFiles }
    property string stamp: ""
    property var strings: ({})
    function loadTheme() {
        const tx = JSON.parse(themeFiles.texts());
        Theme.applyTexts(tx.defaults, tx.colors, tx.user, tx.styles, tx.palettes);
        strings = JSON.parse(themeFiles.strings());
        stamp = themeFiles.stamp();
    }
    Timer { interval: 1000; running: true; repeat: true; onTriggered: if (themeFiles.stamp() !== win.stamp) win.loadTheme() }
    function t(key, ...args) {
        let s = strings[key] !== undefined ? strings[key] : key;
        args.forEach((a, i) => s = s.replace("{" + i + "}", a));
        return s;
    }

    // ---- the file ----
    Files { id: files }
    property string path: ""                 // "" = not saved anywhere yet
    property bool modified: false
    property bool crlf: false
    property string diskStamp: ""
    property bool loading: false
    readonly property string name: path ? path.split("/").pop() : t("text.untitled")
    readonly property string folder: path ? path.slice(0, path.lastIndexOf("/")) || "/" : files.documents()

    function load(p) {
        const r = JSON.parse(files.read(p));
        if (!r.ok) {
            if (r.error === "notfound") { setText(""); path = p; crlf = false; diskStamp = ""; notice(t("text.new_file")); return true }
            notice(t("text.err." + r.error)); return false;
        }
        setText(r.text); path = p; crlf = r.crlf; diskStamp = r.stamp;
        // code: one row per line, with its numbers; notes and the rest: wrapped (Alt+Z changes it)
        wrap = !/\.(sh|bash|fish|zsh|py|rs|c|h|cpp|hpp|go|java|js|ts|qml|lua|json|toml|ya?ml|xml|html|css|scss|sql|php|rb|kt|swift|tsv|ini|conf|cfg|service|desktop|lock|diff|patch)$/i.test(p) && !/\/(Makefile|PKGBUILD|Dockerfile)$/.test(p);
        if (r.warning) notice(t("text.warn." + r.warning));
        return true;
    }
    function setText(s) { loading = true; edit.text = s; loading = false; modified = false; edit.cursorPosition = 0; flick.contentY = 0; flick.contentX = 0 }
    function save() {
        if (!path) { saveAs(); return }
        const e = files.write(path, edit.text, crlf);
        if (e) { notice(t("text.err.save") + ": " + (strings["text.err." + e] ? t("text.err." + e) : e)); return }
        modified = false; diskStamp = files.stamp(path); notice(t("text.saved", name));
    }
    function saveAs(then) {
        prompt.ask(t("text.save_as"), (path || folder + "/" + t("text.default_name")).replace(files.homeDir(), "~"), v => {
            const p = files.expand(v, folder);
            const e = files.write(p, edit.text, crlf);
            if (e) return t("text.err.save") + ": " + (strings["text.err." + e] ? t("text.err." + e) : e);
            path = p; modified = false; diskStamp = files.stamp(p); notice(t("text.saved", name));
            if (then) Qt.callLater(then);
            return "";
        });
    }
    function open() {
        prompt.ask(t("text.open"), folder.replace(files.homeDir(), "~") + "/", v => {
            const p = files.expand(v, folder);
            // with unsaved changes here, it opens in another window
            if (modified || edit.text !== "") { files.newWindow(p); return "" }
            return load(p) ? "" : t("text.err.open");
        });
    }
    // closing with changes: save, leave them, or stay
    property bool closing: false
    onClosing: close => {
        if (!modified || closing) return;
        close.accepted = false;
        prompt.choose(t("text.ask_save", name), t("text.ask_save_detail"), [
            { text: t("text.discard"), danger: true, run: () => { closing = true; win.close() } },
            { text: t("text.cancel"), run: () => {} },
            { text: t("text.save"), active: true, run: () => { if (path) { save(); if (!modified) { closing = true; win.close() } } else saveAs(() => { closing = true; win.close() }) } }
        ]);
    }
    // someone else wrote the file: read it again, unless there are changes here
    Timer {
        interval: 2000; running: win.path !== ""; repeat: true
        onTriggered: {
            const s = files.stamp(win.path);
            if (!s || s === win.diskStamp) return;
            win.diskStamp = s;
            if (win.modified) { win.notice(win.t("text.changed_outside")); return }
            const pos = edit.cursorPosition, y = flick.contentY;
            if (win.load(win.path)) { edit.cursorPosition = Math.min(pos, edit.length); flick.contentY = y; win.notice(win.t("text.reloaded")) }
        }
    }

    Component.onCompleted: {
        loadTheme();
        const args = Qt.application.arguments.slice(1);
        const shot = args.indexOf("--screenshot");
        const given = args.find((a, i) => !a.startsWith("--") && (shot < 0 || i !== shot + 1));
        if (given) load(files.expand(given.replace(/^file:\/\//, ""), files.documents()));
        edit.forceActiveFocus();
        if (Qt.application.arguments.indexOf("--keys") >= 0) keySheet.shown = true;      // for tests: the keys open
    }

    // ---- how it looks: wrapped lines, letter size ----
    property bool wrap: true
    property int letter: Theme.fontText + 2

    // ---- where the cursor is, how many words ----
    readonly property var lineCol: {
        const before = edit.text.slice(0, edit.cursorPosition);
        const nl = before.lastIndexOf("\n");
        let line = 1;
        for (let i = 0; i < before.length; i++) if (before.charCodeAt(i) === 10) line++;
        return [line, edit.cursorPosition - nl];
    }
    property int words: 0
    Timer { id: countLater; interval: 400; onTriggered: { const s = edit.text.trim(); win.words = s === "" ? 0 : s.split(/\s+/).length } }

    // ---- find and replace ----
    property bool finding: false
    property bool replacing: false
    property var found: []                   // where the matches start
    property int foundAt: -1
    function search() {
        const q = findField.text.toLowerCase();
        const out = [];
        if (q) { const s = edit.text.toLowerCase(); let i = s.indexOf(q); while (i >= 0 && out.length < 5000) { out.push(i); i = s.indexOf(q, i + q.length) } }
        found = out;
        foundAt = out.length ? Math.max(0, out.findIndex(i => i >= edit.selectionStart)) : -1;
        showFound(false);
    }
    function showFound(focusText) {
        if (foundAt < 0) return;
        edit.select(found[foundAt], found[foundAt] + findField.text.length);
        if (focusText) edit.forceActiveFocus();
    }
    function nextFound(d) { if (found.length) { foundAt = (foundAt + d + found.length) % found.length; showFound(false) } }
    function replaceOne() {
        if (foundAt < 0) return;
        const at = found[foundAt];
        edit.remove(at, at + findField.text.length);
        edit.insert(at, replaceField.text);
        search();
    }
    function replaceAll() {
        if (!found.length) return;
        const n = found.length, len = findField.text.length;
        for (let k = found.length - 1; k >= 0; k--) { edit.remove(found[k], found[k] + len); edit.insert(found[k], replaceField.text) }
        notice(t("text.replaced", n)); search();
    }
    function startFind(replace) {
        finding = true; replacing = replace;
        if (edit.selectedText && edit.selectedText.indexOf("\n") < 0) findField.text = edit.selectedText;
        findField.focusIt(); search();
    }
    function goToLine() {
        prompt.ask(t("text.go_to"), String(lineCol[0]), v => {
            const n = parseInt(v);
            if (!(n > 0)) return t("text.err.line");
            let pos = 0;
            for (let k = 1; k < n; k++) { const i = edit.text.indexOf("\n", pos); if (i < 0) break; pos = i + 1 }
            edit.cursorPosition = pos; Qt.callLater(() => edit.forceActiveFocus());
            return "";
        });
    }

    property string message: ""
    function notice(m) { message = m; noticeTimer.restart() }
    Timer { id: noticeTimer; interval: 4000; onTriggered: win.message = "" }

    // ---- the keys of the whole window ----
    Shortcut { sequence: "Ctrl+S"; onActivated: win.save() }
    Shortcut { sequence: "Ctrl+Shift+S"; onActivated: win.saveAs() }
    Shortcut { sequence: "Ctrl+O"; onActivated: win.open() }
    Shortcut { sequence: "Ctrl+N"; onActivated: files.newWindow("") }
    Shortcut { sequence: "Ctrl+F"; onActivated: win.startFind(false) }
    Shortcut { sequence: "Ctrl+H"; onActivated: win.startFind(true) }
    Shortcut { sequence: "Ctrl+G"; onActivated: win.goToLine() }
    Shortcut { sequence: "Alt+Z"; onActivated: win.wrap = !win.wrap }
    Shortcut { sequences: ["Ctrl++", "Ctrl+="]; onActivated: win.letter = Math.min(40, win.letter + 1) }
    Shortcut { sequence: "Ctrl+-"; onActivated: win.letter = Math.max(8, win.letter - 1) }
    Shortcut { sequence: "Ctrl+0"; onActivated: win.letter = Theme.fontText + 2 }

    ColumnLayout {
        anchors { fill: parent; margins: Theme.panelPadding }
        spacing: Theme.gapLarge

        // ---- the name, the folder, the buttons ----
        RowLayout {
            Layout.fillWidth: true
            spacing: Theme.gapLarge
            Seal {}
            ColumnLayout {
                Layout.fillWidth: true
                spacing: 0
                Label {
                    Layout.fillWidth: true; elide: Text.ElideMiddle
                    text: win.name + (win.modified ? "  ●" : "")
                    strong: true; font.pixelSize: Theme.fontTitle
                    color: win.modified ? Theme.c.primary : Theme.c.text
                }
                Note { Layout.fillWidth: true; elide: Text.ElideMiddle; text: win.path ? win.folder.replace(files.homeDir(), "~") : win.t("text.not_saved") }
            }
            Bubble { text: "󰝒"; inPanel: true; onClicked: files.newWindow("") }
            Bubble { text: "󰝰"; inPanel: true; onClicked: win.open() }
            Bubble { text: "󰍉"; inPanel: true; active: win.finding; onClicked: win.finding ? (win.finding = false) : win.startFind(false) }
            Bubble { text: "󰖶"; inPanel: true; active: win.wrap; onClicked: win.wrap = !win.wrap }
            Button { text: win.t("text.save"); active: win.modified; onClicked: win.save() }
        }

        // ---- find and replace ----
        ColumnLayout {
            visible: win.finding
            Layout.fillWidth: true
            spacing: Theme.gapMedium
            RowLayout {
                Layout.fillWidth: true
                spacing: Theme.gapMedium
                Label { text: Theme.promptSymbol; color: Theme.c.primary; strong: true; font.pixelSize: Theme.fontSub }
                SearchField {
                    id: findField
                    Layout.fillWidth: true
                    hint: win.t("text.find")
                    onTextChanged: findLater.restart()
                    onAccepted: win.nextFound(1)
                    onMoved: d => win.nextFound(d)
                    onEscaped: { win.finding = false; edit.forceActiveFocus() }
                    Keys.onPressed: e => { if ((e.key === Qt.Key_Return || e.key === Qt.Key_Enter) && (e.modifiers & Qt.ShiftModifier)) { win.nextFound(-1); e.accepted = true } }
                }
                Timer { id: findLater; interval: 150; onTriggered: win.search() }
                Note { text: findField.text === "" ? "" : win.found.length === 0 ? win.t("text.no_match") : win.t("text.match_of", win.foundAt + 1, win.found.length) }
                Bubble { text: "󰅃"; inPanel: true; onClicked: win.nextFound(-1) }
                Bubble { text: "󰅀"; inPanel: true; onClicked: win.nextFound(1) }
                Bubble { text: "󰛔"; inPanel: true; active: win.replacing; onClicked: win.replacing = !win.replacing }
            }
            RowLayout {
                visible: win.replacing
                Layout.fillWidth: true
                spacing: Theme.gapMedium
                Label { text: Theme.promptSymbol; color: Theme.c.primary; strong: true; font.pixelSize: Theme.fontSub; opacity: 0 }
                SearchField { id: replaceField; Layout.fillWidth: true; icon: "󰛔"; hint: win.t("text.replace_with"); onAccepted: win.replaceOne(); onEscaped: { win.finding = false; edit.forceActiveFocus() } }
                Button { text: win.t("text.replace"); onClicked: win.replaceOne() }
                Button { text: win.t("text.replace_all"); onClicked: win.replaceAll() }
            }
        }

        // ---- the text, and the keys' panel when it is open ----
        RowLayout {
            Layout.fillWidth: true; Layout.fillHeight: true
            spacing: Theme.gapLarge
            Rectangle {
                Layout.fillWidth: true; Layout.fillHeight: true
                radius: Theme.radiusCard
                color: Theme.fillCard
                border.width: Theme.borderWidth; border.color: edit.activeFocus ? Theme.lineSelected : Theme.lineIsland
                clip: true

                // the line numbers (only with unwrapped lines: then each line is one row)
                Text {
                    id: numbers
                    visible: !win.wrap
                    x: Theme.gapMedium
                    y: edit.topPadding - flick.contentY
                    width: Math.max(2, String(edit.lineCount).length) * win.letter * 0.62
                    horizontalAlignment: Text.AlignRight
                    font.family: Theme.fontFamily; font.pixelSize: win.letter
                    color: Theme.c.text_dim; opacity: 0.6
                    text: { let s = ""; for (let i = 1; i <= edit.lineCount; i++) s += i + "\n"; return s }
                }
                Flickable {
                    id: flick
                    anchors { fill: parent; leftMargin: win.wrap ? 0 : numbers.width + Theme.gapMedium * 2 }
                    contentWidth: win.wrap ? width : Math.max(width, edit.implicitWidth)
                    contentHeight: edit.implicitHeight
                    clip: true
                    boundsBehavior: Flickable.StopAtBounds
                    function ensureVisible(r) {
                        if (width <= 0 || height <= 0) return;       // still being laid out: it would jump for nothing
                        if (r.y < contentY) contentY = r.y;
                        else if (r.y + r.height > contentY + height) contentY = r.y + r.height - height;
                        if (!win.wrap) {
                            if (r.x < contentX) contentX = Math.max(0, r.x - Theme.gapLarge);
                            else if (r.x > contentX + width - Theme.gapLarge) contentX = r.x - width + Theme.gapLarge * 3;
                        }
                    }
                    // the current line, softly
                    Rectangle {
                        y: edit.cursorRectangle.y; width: flick.contentWidth; height: edit.cursorRectangle.height
                        color: Qt.alpha(Theme.c.primary, edit.activeFocus ? 0.07 : 0)
                    }
                    TextEdit {
                        id: edit
                        width: win.wrap ? flick.width : Math.max(flick.width, implicitWidth)
                        topPadding: Theme.gapLarge; bottomPadding: Theme.gapLarge * 4
                        leftPadding: win.wrap ? Theme.gapLarge * 1.5 : Theme.gapSmall; rightPadding: Theme.gapLarge
                        wrapMode: win.wrap ? TextEdit.Wrap : TextEdit.NoWrap
                        textFormat: TextEdit.PlainText
                        font.family: Theme.fontFamily; font.pixelSize: win.letter
                        color: Theme.c.text
                        selectionColor: Qt.alpha(Theme.c.primary, 0.35); selectedTextColor: Theme.c.text
                        persistentSelection: true; selectByMouse: true
                        tabStopDistance: fm.advanceWidth * 4
                        cursorDelegate: Rectangle { width: 2; color: Theme.c.primary; visible: edit.activeFocus
                            SequentialAnimation on opacity { running: edit.activeFocus; loops: Animation.Infinite
                                NumberAnimation { to: 0; duration: 500 } NumberAnimation { to: 1; duration: 500 } } }
                        onCursorRectangleChanged: flick.ensureVisible(cursorRectangle)
                        onTextChanged: { if (!win.loading) win.modified = true; countLater.restart() }
                        FontMetrics { id: fm; font: edit.font }
                    }
                }
            }
            KeySheet {
                id: keySheet
                title: win.t("keys.title")
                groups: [
                    { title: win.t("keys.group.file"), keys: [
                        { keys: ["Ctrl", "S"], text: win.t("text.save") }, { keys: ["Ctrl", "Shift", "S"], text: win.t("text.save_as") },
                        { keys: ["Ctrl", "O"], text: win.t("text.open") }, { keys: ["Ctrl", "N"], text: win.t("keys.new_window") } ] },
                    { title: win.t("keys.group.edit"), keys: [
                        { keys: ["Ctrl", "Z"], text: win.t("view.key_undo") }, { keys: ["Ctrl", "Shift", "Z"], text: win.t("keys.redo") },
                        { keys: ["Ctrl", "F"], text: win.t("text.key_find") }, { keys: ["Ctrl", "H"], text: win.t("text.replace") },
                        { keys: ["Ctrl", "G"], text: win.t("text.go_to") } ] },
                    { title: win.t("keys.group.view"), keys: [
                        { keys: ["Alt", "Z"], text: win.t("text.key_wrap") }, { keys: ["Ctrl", "+"], text: win.t("keys.bigger") },
                        { keys: ["Ctrl", "−"], text: win.t("keys.smaller") }, { keys: ["Ctrl", "0"], text: win.t("keys.normal_size") },
                        { keys: ["F1"], text: win.t("keys.toggle") } ] }
                ]
            }
        }

        // ---- where, how much, and what happened ----
        RowLayout {
            Layout.fillWidth: true
            spacing: Theme.gapLarge
            Note { text: win.t("text.line_col", win.lineCol[0], win.lineCol[1]) + "  ·  " + win.t("text.words", win.words) + "  ·  " + (win.crlf ? "CRLF" : "LF") + "  ·  UTF-8" }
            Label {
                Layout.fillWidth: true
                text: win.message; color: Theme.c.primary; elide: Text.ElideRight
                opacity: win.message !== "" ? 1 : 0
                Behavior on opacity { NumberAnimation { duration: Theme.timeFade } }
            }
            Bubble { text: "󰌌"; inPanel: true; active: keySheet.shown; onClicked: keySheet.toggle() }
        }
    }

    // what is remembered for the next time: whether the keys' panel was open
    Settings {
        location: StandardPaths.writableLocation(StandardPaths.GenericStateLocation) + "/wabi/apps.ini"
        category: "wabitext"
        property alias keys: keySheet.shown
    }
    Prompt { id: prompt; tr: win.t; onClosed: edit.forceActiveFocus() }
    Shortcut { sequences: ["F1", "Ctrl+/"]; onActivated: keySheet.toggle() }

    // test hook: --screenshot FILE.png
    Timer {
        interval: 900
        running: Qt.application.arguments.indexOf("--screenshot") >= 0
        onTriggered: {
            const file = Qt.application.arguments[Qt.application.arguments.indexOf("--screenshot") + 1];
            win.contentItem.grabToImage(r => { r.saveToFile(file); Qt.quit() });
        }
    }
}
