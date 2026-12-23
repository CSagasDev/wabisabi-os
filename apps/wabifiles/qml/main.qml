// Wabi Files · the file manager of Wabi, with the desktop's flavor (module Wabi: theme, pieces, the smile).
// On top: the seal, ← → ↑, where you are (each part takes you there) and the views; the prompt to search in the folder;
// the user's folders and the disks (with their space; one not mounted mounts with a click). Then the folder, as a list
// with columns or as a grid with thumbnails, and at the bottom how many there are and the keys.
// Keys: ↑ ↓ (← → in the grid) choose, with Shift several · Enter opens · Backspace or Alt+↑ goes up · Alt+← → back and
// forward · typing searches · Ctrl+C/X/V · F2 renames · Supr to the trash · Ctrl+Shift+N new folder · Ctrl+H hidden ·
// Ctrl+A all · Ctrl+1/2 list or grid · the menu key or Shift+F10 the menu · Esc clears the search, then the choice.
// --screenshot FILE.png (with QT_QPA_PLATFORM=offscreen): draws the window, saves it and quits (for tests).
import QtQuick
import QtQuick.Layouts
import QtQuick.Window
import QtCore
import Wabi
import wabi.files
import "kinds.js" as Kinds

Window {
    id: win
    width: 1100; height: 700
    visible: true
    title: t("files.title")
    color: Theme.c.surface

    Rectangle { anchors.fill: parent; color: Theme.c.surface }     // the window color is not part of a screenshot

    // ---- the shared theme and the texts: read now, and again whenever one of their files changes ----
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
    // wabifiles [FOLDER] [--grid]: where it opens (a file: its folder) and, for tests, the grid view
    Component.onCompleted: {
        loadTheme();
        places = JSON.parse(folder.places()); disks = JSON.parse(folder.disks());
        try { saved = JSON.parse(folder.readState()) } catch (e) { saved = {} }
        const args = Qt.application.arguments.slice(1);
        const shot = args.indexOf("--screenshot");
        const start = args.find((a, i) => !a.startsWith("--") && (shot < 0 || i !== shot + 1));
        if (start) { const p = start.replace(/^file:\/\//, "").replace(/\/$/, "") || "/"; path = JSON.parse(folder.list(p, false)).ok ? p : (p.slice(0, p.lastIndexOf("/")) || home) }
        const look = lookOf(path); sortBy = look.sortBy; sortDown = look.sortDown; view = look.view;
        if (args.indexOf("--grid") >= 0) view = "grid";
        load();
        (view === "list" ? list : grid).forceActiveFocus();
        if (Qt.application.arguments.indexOf("--keys") >= 0) keySheet.shown = true;      // for tests: the keys open
    }
    function t(key, ...args) {
        let s = strings[key] !== undefined ? strings[key] : key;
        args.forEach((a, i) => s = s.replace("{" + i + "}", a));
        return s;
    }
    readonly property var locale: Qt.locale(strings["files.locale"] || "es_MX")
    function dateText(secs) { return Kinds.date(secs, locale, t("files.today"), t("files.yesterday")) }

    // ---- where we are ----
    Folder { id: folder }
    readonly property string home: folder.home()
    readonly property string trashDir: home + "/.local/share/Trash/files"
    property string path: home
    property var history: []
    property var future: []
    property bool hidden: false
    property string view: "list"             // list · grid
    property string sortBy: "name"           // name · size · mtime
    property bool sortDown: false
    property var raw: []
    property string error: ""
    property string dirStamp: ""
    property var places: []
    property var disks: []
    readonly property bool inTrash: path === trashDir

    function load() {
        const r = JSON.parse(folder.list(path, hidden));
        error = r.ok ? "" : r.error;
        raw = r.ok ? r.items : [];
        dirStamp = folder.stamp(path);
    }
    function go(p) {
        if (!p || p === path) return;
        history = history.concat([path]); future = [];
        enter(p);
    }
    // ---- each folder remembers its order and view (the first time: Downloads newest first, Pictures as a grid) ----
    property var saved: ({})
    function placeOf(p) { const pl = places.find(x => x.path === p && x.id !== "home"); return pl ? pl.id : "" }
    function lookOf(p) {
        if (saved[p]) return saved[p];
        return ({ downloads: { sortBy: "mtime", sortDown: true, view: "list" },
                  pictures: { sortBy: "name", sortDown: false, view: "grid" } })[placeOf(p)]
               || { sortBy: "name", sortDown: false, view: "list" };
    }
    function remember() {
        const s = Object.assign({}, saved);
        s[path] = { sortBy: sortBy, sortDown: sortDown, view: view };
        saved = s;
        folder.writeState(JSON.stringify(s));
    }
    function setView(v) { if (view !== v) { view = v; remember(); Qt.callLater(() => (view === "list" ? list : grid).forceActiveFocus()) } }

    function enter(p) {
        path = p; search.clear(); chosen = ({}); current = -1;
        const look = lookOf(p); sortBy = look.sortBy; sortDown = look.sortDown; view = look.view;
        load();
        view === "list" ? list.positionViewAtBeginning() : grid.positionViewAtBeginning();
    }
    function back() { if (history.length) { future = [path].concat(future); const p = history[history.length - 1]; history = history.slice(0, -1); enter(p) } }
    function forward() { if (future.length) { history = history.concat([path]); const p = future[0]; future = future.slice(1); enter(p) } }
    function up() {
        if (path === "/") return;
        const was = path.slice(path.lastIndexOf("/") + 1);
        go(path.slice(0, path.lastIndexOf("/")) || "/");
        // the highlight lands on the folder we came from
        Qt.callLater(() => { const i = shown.findIndex(x => x.name === was); if (i >= 0) { current = i; reveal() } });
    }

    // ---- what is shown: searched, sorted (folders first) ----
    readonly property string query: search.text.trim().toLowerCase()
    readonly property var shown: {
        const q = query;
        const a = raw.filter(x => q === "" || x.name.toLowerCase().indexOf(q) >= 0);
        const by = { name: (x, y) => x.name.localeCompare(y.name, undefined, { numeric: true, sensitivity: "base" }),
                     size: (x, y) => x.size - y.size, mtime: (x, y) => x.mtime - y.mtime }[sortBy];
        // at home, the user's folders always first and in the order of the top row (Downloads, Documents…)
        const pinned = path === home ? places.filter(x => x.id !== "home").map(x => x.path) : [];
        const pin = x => { const i = pinned.indexOf(x.path); return i < 0 ? pinned.length : i };
        a.sort((x, y) => (pin(x) - pin(y)) || (y.dir - x.dir) || (sortDown ? -by(x, y) : by(x, y)) || x.name.localeCompare(y.name));
        return a;
    }
    function sort(key) { if (sortBy === key) sortDown = !sortDown; else { sortBy = key; sortDown = key !== "name" } remember() }

    // ---- choosing: the current one (keys) and the chosen ones (several) ----
    property int current: -1                 // -1: none (a click on the empty part, or just entered)
    property var chosen: ({})                // path → true
    property int anchor: 0                   // where Shift starts
    readonly property int chosenCount: Object.keys(chosen).length
    function targets() {
        const c = shown.filter(x => chosen[x.path]);
        return c.length ? c : (shown[current] ? [shown[current]] : []);
    }
    function choose(i, mods) {
        if (i < 0 || i >= shown.length) return;
        if (mods & Qt.ShiftModifier) {
            const c = {}; const [a, b] = [Math.min(anchor, i), Math.max(anchor, i)];
            for (let k = a; k <= b; k++) c[shown[k].path] = true;
            chosen = c;
        } else if (mods & Qt.ControlModifier) {
            const c = Object.assign({}, chosen);
            if (c[shown[i].path]) delete c[shown[i].path]; else c[shown[i].path] = true;
            chosen = c; anchor = i;
        } else { chosen = ({}); anchor = i }
        current = i; reveal();
    }
    function move(d, mods) {
        if (current < 0) { choose(d > 0 ? 0 : shown.length - 1, mods); return }      // the first arrow starts at the edge
        choose(Math.max(0, Math.min(shown.length - 1, current + d)), mods);
    }
    // a click on anything that is not a file: nothing chosen, nothing marked; with the right button inside the folder,
    // the folder's menu
    function clearChoice() { chosen = ({}); current = -1; (view === "list" ? list : grid).forceActiveFocus() }
    function emptyClick(m, item) {
        clearChoice();
        if (m.button === Qt.RightButton) { const p = item.mapToItem(win.contentItem, m.x, m.y); openMenu(p.x, p.y, false) }
    }
    function emptyTap(point, button, item) {
        clearChoice();
        if (button === Qt.RightButton) { const p = item.mapToItem(win.contentItem, point.position.x, point.position.y); openMenu(p.x, p.y, false) }
    }
    function reveal() { if (current < 0) return; view === "list" ? list.positionViewAtIndex(current, ListView.Contain) : grid.positionViewAtIndex(current, GridView.Contain) }
    function selectAll() { const c = {}; shown.forEach(x => c[x.path] = true); chosen = c }
    function openItem(it) { if (!it) return; if (it.dir) go(it.path); else notice(errText(folder.open(it.path))) }

    // ---- the clipboard: copy or cut here, paste here (also what another app copied) ----
    property var clip: ({ paths: [], cut: false })
    function copy(cut) {
        const p = targets().map(x => x.path);
        if (!p.length) return;
        clip = { paths: p, cut: cut };
        folder.exportClipboard(JSON.stringify(p));
        notice(t(cut ? "files.done.cut" : "files.done.copied", p.length));
    }
    function paste() {
        let p = clip.paths, cut = clip.cut;
        if (!p.length) { p = JSON.parse(folder.clipboardFiles()); cut = false }
        if (!p.length) return;
        startOp(cut ? "move" : "copy", p, path);
        if (cut) clip = { paths: [], cut: false };
    }

    // ---- what takes a while: it runs apart; the timer asks what ended ----
    property int busy: 0
    property string busyKind: ""
    property var after: ({})                 // op number → what to do when it ends
    function startOp(kind, paths, dest, then) {
        const id = folder.start(kind, JSON.stringify(paths), dest || "");
        busy++; busyKind = kind;
        if (then) { const a = Object.assign({}, after); a[id] = then; after = a }
        pollTimer.interval = 200;
    }
    Timer {
        id: pollTimer
        interval: 1500; running: true; repeat: true
        onTriggered: {
            const r = JSON.parse(folder.poll());
            for (const d of r.done) {
                const then = win.after[d.id];
                if (then) { then(d); const a = Object.assign({}, win.after); delete a[d.id]; win.after = a }
                else if (!d.ok) win.notice(win.errText(d.msg));
                else if (d.kind === "copy" || d.kind === "move") win.notice(win.t("files.done." + d.kind, d.msg));
                else if (d.kind === "trash") win.notice(win.t("files.done.trash"));
                else if (d.kind === "emptyTrash") win.notice(win.t("files.done.empty"));
            }
            win.busy = r.running;
            interval = r.running > 0 ? 200 : 1500;
            if (folder.stamp(win.path) !== win.dirStamp || r.done.length) win.load();
        }
    }
    Timer { interval: 4000; running: true; repeat: true; onTriggered: win.disks = JSON.parse(folder.disks()) }

    function trash() {
        const p = targets().map(x => x.path);
        if (p.length) startOp("trash", p, "");
    }
    function openDisk(d) {
        if (d.mount) { go(d.mount); return }
        notice(t("files.busy.mount"));
        startOp("mount", [d.dev], "", r => { win.disks = JSON.parse(folder.disks()); if (r.ok && r.msg) win.go(r.msg); else win.notice(win.errText(r.msg)) });
    }
    function newFolder() {
        ask.ask(t("files.ask.new_folder"), folder.freeName(path, t("files.new_folder_name")), name => {
            const e = folder.mkdir(path + "/" + name);
            if (!e) { load(); const i = shown.findIndex(x => x.name === name); if (i >= 0) choose(i, 0) }
            return e;
        });
    }
    function newFile() {
        ask.ask(t("files.ask.new_file"), folder.freeName(path, t("files.new_file_name")), name => {
            const e = folder.newFile(path + "/" + name);
            if (!e) { load(); const i = shown.findIndex(x => x.name === name); if (i >= 0) choose(i, 0) }
            return e;
        });
    }
    function rename() {
        const it = targets()[0];
        if (!it) return;
        ask.ask(t("files.ask.rename"), it.name, name => {
            if (name === it.name) return "";
            const e = folder.rename(it.path, path + "/" + name);
            if (!e) { load(); const i = shown.findIndex(x => x.name === name); if (i >= 0) choose(i, 0) }
            return e;
        });
    }
    function showProps() {
        const it = targets()[0];
        if (!it) return;
        props.show(it, JSON.parse(folder.props(it.path)));
        if (it.dir) startOp("size", [it.path], "", r => props.folderSize = r.ok ? Kinds.size(Number(r.msg)) : "");
    }
    function errText(e) {
        if (!e) return "";
        const known = ["exists", "denied", "notfound", "inside", "failed"];
        return known.indexOf(e) >= 0 ? t("files.err." + e) : t("files.err.failed") + ": " + e;
    }

    // ---- the menu: on a file (or several), on the empty folder, or "open with" ----
    function openMenu(x, y, onItem) {
        const k = targets(), one = k.length === 1 ? k[0] : null;
        const hasClip = clip.paths.length > 0;
        const entries = onItem ? [
            { icon: "󰏌", text: t("files.menu.open"), keys: ["Enter"], run: () => k.forEach(openItem) },
            { icon: "󰗋", text: t("files.menu.open_with"), enabled: !!one && !one.dir, run: () => openWith(one, x, y) },
            { icon: "󰆍", text: t("files.menu.terminal"), enabled: !!one && one.dir, run: () => folder.terminal(one.path) },
            { line: true },
            { icon: "󰆏", text: t("files.menu.copy"), keys: ["Ctrl", "C"], run: () => copy(false) },
            { icon: "󰆐", text: t("files.menu.cut"), keys: ["Ctrl", "X"], run: () => copy(true) },
            { icon: "󰑕", text: t("files.menu.rename"), keys: ["F2"], enabled: !!one, run: rename },
            { icon: "󰩺", text: t("files.menu.trash"), keys: [t("files.key.del")], enabled: !inTrash, run: trash },
            { line: true },
            { icon: "󰋼", text: t("files.menu.props"), enabled: !!one, run: showProps }
        ] : [
            { icon: "󰉗", text: t("files.menu.new_folder"), keys: ["Ctrl", "Shift", "N"], enabled: !inTrash, run: newFolder },
            { icon: "󰝒", text: t("files.menu.new_file"), enabled: !inTrash, run: newFile },
            { icon: "󰆒", text: t("files.menu.paste"), keys: ["Ctrl", "V"], enabled: !inTrash, run: paste },
            { line: true },
            { icon: "󰆍", text: t("files.menu.terminal"), run: () => folder.terminal(path) },
            { icon: hidden ? "󰘓" : "󰈈", text: t(hidden ? "files.menu.hidden_hide" : "files.menu.hidden_show"), keys: ["Ctrl", "H"], run: () => { hidden = !hidden; load() } },
            { icon: "󰒆", text: t("files.menu.select_all"), keys: ["Ctrl", "A"], run: selectAll },
            { icon: "󰒺", text: t("files.menu.sort") + "  ›", run: () => menu.show(x, y, sortEntries()) }
        ].concat(inTrash ? [{ line: true }, { icon: "󰩹", text: t("files.menu.empty_trash"), run: () => startOp("emptyTrash", [], "") }] : []);
        menu.show(x, y, entries);
    }
    function sortEntries() {
        return ["name", "mtime", "size"].map(k => ({
            icon: sortBy === k ? "󰄬" : "", text: t("files.menu.sort_" + k) + (sortBy === k ? (sortDown ? "  ↓" : "  ↑") : ""),
            run: () => { if (sortBy !== k) sort(k) }
        })).concat([{ line: true }, { icon: "󰒿", text: t("files.menu.sort_flip"), run: () => { sortDown = !sortDown; remember() } }]);
    }
    function openWith(it, x, y) {
        const r = JSON.parse(folder.openWithApps(it.path));
        const entries = r.apps.length ? r.apps.map(a => ({ icon: a.default ? "󰄬" : "󰀻", text: a.name + (a.default ? "  ·  " + t("files.default_app") : ""),
                                                         run: () => notice(errText(folder.openWith(a.id, it.path))) }))
                                      : [{ icon: "󰅙", text: t("files.no_apps"), enabled: false }];
        menu.show(x, y, entries);
    }

    // ---- a short message at the bottom (copied, moved, what went wrong) ----
    property string message: ""
    function notice(m) { if (!m) return; message = m; noticeTimer.restart() }
    Timer { id: noticeTimer; interval: 3500; onTriggered: win.message = "" }

    // ---- the keys of the folder (the list or the grid has the focus) ----
    function keyPressed(e) {
        const ctrl = e.modifiers & Qt.ControlModifier, alt = e.modifiers & Qt.AltModifier, shift = e.modifiers & Qt.ShiftModifier;
        const cols = view === "grid" ? Math.max(1, Math.floor(grid.width / grid.cellWidth)) : 1;
        if (alt && e.key === Qt.Key_Left) back();
        else if (alt && e.key === Qt.Key_Right) forward();
        else if (alt && e.key === Qt.Key_Up) up();
        else if (e.key === Qt.Key_Up) move(-cols, e.modifiers);
        else if (e.key === Qt.Key_Down) move(cols, e.modifiers);
        else if (view === "grid" && e.key === Qt.Key_Left) move(-1, e.modifiers);
        else if (view === "grid" && e.key === Qt.Key_Right) move(1, e.modifiers);
        else if (e.key === Qt.Key_Home) choose(0, e.modifiers);
        else if (e.key === Qt.Key_End) choose(shown.length - 1, e.modifiers);
        else if (e.key === Qt.Key_Return || e.key === Qt.Key_Enter) targets().forEach(openItem);
        else if (e.key === Qt.Key_Backspace) up();
        else if (e.key === Qt.Key_Delete) trash();
        else if (e.key === Qt.Key_F2) rename();
        else if (e.key === Qt.Key_F5) load();
        else if (e.key === Qt.Key_F1) keySheet.toggle();
        else if (e.key === Qt.Key_Menu || (shift && e.key === Qt.Key_F10)) openMenu(content.width / 2, content.height / 3, targets().length > 0);
        else if (ctrl && shift && e.key === Qt.Key_N) newFolder();
        else if (ctrl && e.key === Qt.Key_C) copy(false);
        else if (ctrl && e.key === Qt.Key_X) copy(true);
        else if (ctrl && e.key === Qt.Key_V) paste();
        else if (ctrl && e.key === Qt.Key_A) selectAll();
        else if (ctrl && e.key === Qt.Key_H) { hidden = !hidden; load() }
        else if (ctrl && e.key === Qt.Key_F) search.focusIt();
        else if (ctrl && e.key === Qt.Key_1) setView("list");
        else if (ctrl && e.key === Qt.Key_2) setView("grid");
        else if (e.key === Qt.Key_Escape) { if (search.text !== "") search.clear(); else chosen = ({}) }
        else if (!ctrl && !alt && e.text !== "" && e.text >= " ") { search.focusIt(); search.text += e.text }
        else return;
        e.accepted = true;
    }

    Item {
        anchors.fill: parent
        // a tap on anything that does not take it (titles, the empty top, the bottom line…): clears the choice
        TapHandler { acceptedButtons: Qt.LeftButton; onTapped: win.clearChoice() }
        // the mouse's back and forward buttons
        MouseArea { anchors.fill: parent; acceptedButtons: Qt.BackButton | Qt.ForwardButton
                    onPressed: m => m.button === Qt.BackButton ? win.back() : win.forward() }

        // a breath of the primary at the top, like the menu and the Hub
        Rectangle {
            anchors { left: parent.left; right: parent.right; top: parent.top }
            height: Theme.sealSize * 3
            gradient: Gradient {
                GradientStop { position: 0; color: Qt.alpha(Theme.c.primary, 0.06) }
                GradientStop { position: 1; color: "transparent" }
            }
        }

        ColumnLayout {
            anchors { fill: parent; margins: Theme.panelPadding }
            spacing: Theme.gapLarge

            // ---- the seal, ← → ↑, where we are, the views ----
            RowLayout {
                Layout.fillWidth: true
                spacing: Theme.gapLarge
                Seal {}
                Label { text: win.t("files.title"); strong: true; font.pixelSize: Theme.fontTitle }
                Row {
                    spacing: Theme.gapSmall
                    Bubble { text: "󰁍"; inPanel: true; dim: win.history.length === 0; onClicked: win.back() }
                    Bubble { text: "󰁔"; inPanel: true; dim: win.future.length === 0; onClicked: win.forward() }
                    Bubble { text: "󰁝"; inPanel: true; dim: win.path === "/"; onClicked: win.up() }
                }
                // where we are: ~ / Projects / wabi…; each part takes you there
                Flickable {
                    Layout.fillWidth: true
                    implicitHeight: crumbs.implicitHeight
                    contentWidth: crumbs.implicitWidth; clip: true
                    interactive: contentWidth > width
                    onContentWidthChanged: contentX = Math.max(0, contentWidth - width)
                    Row {
                        id: crumbs
                        spacing: Theme.gapSmall
                        Repeater {
                            model: {
                                const inHome = win.path === win.home || win.path.startsWith(win.home + "/");
                                const rest = inHome ? win.path.slice(win.home.length) : win.path;
                                const parts = rest.split("/").filter(x => x);
                                const out = [{ name: inHome ? "~" : "/", path: inHome ? win.home : "/" }];
                                let acc = inHome ? win.home : "";
                                for (const p of parts) { acc += "/" + p; out.push({ name: p, path: acc }) }
                                return out;
                            }
                            Row {
                                required property var modelData
                                required property int index
                                spacing: Theme.gapSmall
                                Label { visible: index > 0; text: "/"; color: Theme.c.text_dim; font.pixelSize: Theme.fontSub; anchors.verticalCenter: parent.verticalCenter }
                                Label {
                                    anchors.verticalCenter: parent.verticalCenter
                                    text: modelData.name
                                    font.pixelSize: Theme.fontSub
                                    strong: modelData.path === win.path
                                    color: crumbArea.containsMouse || modelData.path === win.path ? Theme.c.primary : Theme.c.text
                                    MouseArea { id: crumbArea; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: win.go(modelData.path) }
                                }
                            }
                        }
                    }
                }
                Row {
                    spacing: Theme.gapSmall
                    Bubble { text: win.hidden ? "󰈈" : "󰘓"; inPanel: true; active: win.hidden; onClicked: { win.hidden = !win.hidden; win.load() } }
                    Bubble { text: "󰕲"; inPanel: true; active: win.view === "list"; onClicked: win.setView("list") }
                    Bubble { text: "󰕰"; inPanel: true; active: win.view === "grid"; onClicked: win.setView("grid") }
                }
            }

            // ---- the prompt: searching in this folder ----
            RowLayout {
                Layout.fillWidth: true
                spacing: Theme.gapMedium
                Label { text: Theme.promptSymbol; color: Theme.c.primary; strong: true; font.pixelSize: Theme.fontSub }
                SearchField {
                    id: search
                    Layout.fillWidth: true
                    icon: ""; hint: win.t("files.search")
                    onMoved: d => { win.move(d, 0); (win.view === "list" ? list : grid).forceActiveFocus() }
                    onAccepted: { win.targets().forEach(win.openItem); (win.view === "list" ? list : grid).forceActiveFocus() }
                    onEscaped: { clear(); (win.view === "list" ? list : grid).forceActiveFocus() }
                    onTextChanged: win.current = 0
                }
            }

            // ---- the user's folders, the disks and the trash ----
            Flow {
                Layout.fillWidth: true
                spacing: Theme.gapSmall
                Repeater {
                    model: win.places
                    Chip {
                        required property var modelData
                        icon: ({ home: "󰋜", documents: "󰈙", downloads: "󰉍", pictures: "󰋩", music: "󰎆", videos: "󰕧" })[modelData.id] || "󰉋"
                        text: win.t("files.place." + modelData.id)
                        active: modelData.id === "home" ? win.path === win.home : (win.path === modelData.path || win.path.startsWith(modelData.path + "/"))
                        onClicked: win.go(modelData.path)
                    }
                }
                Rectangle { width: Theme.borderWidth; height: Theme.controlHeight; color: Theme.lineIsland }
                Repeater {
                    model: win.disks
                    Chip {
                        required property var modelData
                        icon: modelData.removable ? "󰕓" : (modelData.fstype.indexOf("ntfs") === 0 ? "󰨡" : "󰋊")
                        text: modelData.system ? win.t("files.system") : (modelData.label || modelData.dev.split("/").pop())
                        // what is left, which is what matters; the line at the bottom shows how full it is
                        detail: modelData.mount ? win.t("files.disk.free", Kinds.size(Math.max(0, modelData.size - modelData.used))) : ""
                        part: modelData.mount && modelData.size > 0 ? modelData.used / modelData.size : -1
                        active: modelData.mount !== "" && (modelData.system ? win.path === "/" : (win.path === modelData.mount || win.path.startsWith(modelData.mount + "/")))
                        onClicked: win.openDisk(modelData)
                    }
                }
                Chip { icon: "󰩺"; text: win.t("files.trash"); active: win.inTrash; onClicked: win.go(win.trashDir) }
            }

            // ---- the folder, and the keys' panel when it is open ----
            RowLayout {
                Layout.fillWidth: true; Layout.fillHeight: true
                spacing: Theme.gapLarge
                Rectangle {
                    id: content
                    Layout.fillWidth: true; Layout.fillHeight: true
                    radius: Theme.radiusCard
                    color: Theme.fillCard
                    border.width: Theme.borderWidth; border.color: Theme.lineIsland
                    clip: true
                    readonly property real sizeWidth: Theme.sealSize * 2.2
                    readonly property real dateWidth: Theme.sealSize * 3.6

                    // a click on the empty part: clears the choice; right click: the folder's menu
                    MouseArea {
                        anchors.fill: parent
                        acceptedButtons: Qt.LeftButton | Qt.RightButton
                        onPressed: m => win.emptyClick(m, this)
                    }

                    // the columns' titles (list): a click sorts by it, again turns it around
                    RowLayout {
                        id: heads
                        visible: win.view === "list"
                        anchors { left: parent.left; right: parent.right; top: parent.top; margins: Theme.gapMedium
                                  leftMargin: Theme.gapMedium + Theme.controlMargin + Theme.launcherTile + Theme.gapLarge
                                  rightMargin: Theme.gapMedium + Theme.controlMargin }
                        height: Theme.controlHeight * 0.8
                        spacing: Theme.gapLarge
                        Repeater {
                            model: [["name", 0], ["size", content.sizeWidth], ["mtime", content.dateWidth]]
                            Item {
                                required property var modelData
                                Layout.fillWidth: modelData[1] === 0
                                Layout.preferredWidth: modelData[1]
                                implicitHeight: headLabel.implicitHeight
                                Note {
                                    id: headLabel
                                    anchors { left: modelData[0] === "name" ? parent.left : undefined; right: modelData[0] === "name" ? undefined : parent.right }
                                    text: win.t("files.col." + modelData[0]) + (win.sortBy === modelData[0] ? (win.sortDown ? "  ↓" : "  ↑") : "")
                                    color: win.sortBy === modelData[0] || headArea.containsMouse ? Theme.c.primary : Theme.c.text_dim
                                }
                                MouseArea { id: headArea; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: win.sort(modelData[0]) }
                            }
                        }
                    }

                    ListView {
                        id: list
                        visible: win.view === "list"
                        anchors { fill: parent; margins: Theme.gapMedium; topMargin: heads.height + Theme.gapMedium * 2 }
                        model: win.view === "list" ? win.shown : []
                        clip: true
                        currentIndex: win.current
                        highlightFollowsCurrentItem: false
                        boundsBehavior: Flickable.StopAtBounds
                        Keys.onPressed: e => win.keyPressed(e)
                        // a tap on the empty part of the view (it keeps the press, to scroll by dragging): clears the choice
                        TapHandler { acceptedButtons: Qt.LeftButton | Qt.RightButton; onTapped: (point, button) => win.emptyTap(point, button, list) }
                        delegate: FileRow {
                            required property var modelData
                            required property int index
                            width: ListView.view.width
                            item: modelData
                            current: index === win.current && list.activeFocus
                            chosen: !!win.chosen[modelData.path]
                            cut: win.clip.cut && win.clip.paths.indexOf(modelData.path) >= 0
                            sizeWidth: content.sizeWidth; dateWidth: content.dateWidth
                            sizeText: modelData.dir ? "" : Kinds.size(modelData.size)
                            dateText: win.dateText(modelData.mtime)
                            onPressed: m => { list.forceActiveFocus(); if (m.button === Qt.RightButton && win.chosen[modelData.path]) { win.current = index; return } win.choose(index, m.modifiers) }
                            onOpened: win.openItem(modelData)
                            onMenu: (x, y) => { const p = mapToItem(win.contentItem, x, y); win.openMenu(p.x, p.y, true) }
                        }
                    }
                    // the grid has no columns: the same sorting, in one line
                    RowLayout {
                        id: gridHeads
                        visible: win.view === "grid"
                        anchors { left: parent.left; right: parent.right; top: parent.top; margins: Theme.gapMedium; leftMargin: Theme.gapMedium + Theme.controlMargin }
                        height: Theme.controlHeight * 0.8
                        spacing: Theme.gapLarge * 2
                        Note { text: win.t("files.sort_by") }
                        Repeater {
                            model: ["name", "mtime", "size"]
                            Note {
                                required property string modelData
                                text: win.t("files.col." + modelData) + (win.sortBy === modelData ? (win.sortDown ? "  ↓" : "  ↑") : "")
                                color: win.sortBy === modelData || sortArea.containsMouse ? Theme.c.primary : Theme.c.text_dim
                                MouseArea { id: sortArea; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: win.sort(parent.modelData) }
                            }
                        }
                        Item { Layout.fillWidth: true }
                    }
                    GridView {
                        id: grid
                        visible: win.view === "grid"
                        anchors { fill: parent; margins: Theme.gapMedium; topMargin: gridHeads.height + Theme.gapMedium * 2 }
                        model: win.view === "grid" ? win.shown : []
                        clip: true
                        cellWidth: Math.floor(width / Math.max(1, Math.floor(width / (Theme.sealSize * 3.4))))
                        cellHeight: cellWidth * 0.62 + Theme.gapLarge * 2 + Theme.fontText * 3
                        currentIndex: win.current
                        highlightFollowsCurrentItem: false
                        boundsBehavior: Flickable.StopAtBounds
                        Keys.onPressed: e => win.keyPressed(e)
                        // a tap on the empty part of the view (it keeps the press, to scroll by dragging): clears the choice
                        TapHandler { acceptedButtons: Qt.LeftButton | Qt.RightButton; onTapped: (point, button) => win.emptyTap(point, button, grid) }
                        delegate: FileTile {
                            required property var modelData
                            required property int index
                            width: GridView.view.cellWidth; height: GridView.view.cellHeight
                            item: modelData
                            current: index === win.current && grid.activeFocus
                            chosen: !!win.chosen[modelData.path]
                            cut: win.clip.cut && win.clip.paths.indexOf(modelData.path) >= 0
                            onPressed: m => { grid.forceActiveFocus(); if (m.button === Qt.RightButton && win.chosen[modelData.path]) { win.current = index; return } win.choose(index, m.modifiers) }
                            onOpened: win.openItem(modelData)
                            onMenu: (x, y) => { const p = mapToItem(win.contentItem, x, y); win.openMenu(p.x, p.y, true) }
                        }
                    }
                    // empty, nothing found, no permission
                    Note {
                        anchors.centerIn: parent
                        visible: win.shown.length === 0
                        text: win.error !== "" ? win.t("files." + win.error)
                            : win.query !== "" ? win.t("files.nothing", search.text.trim())
                            : win.t(win.inTrash ? "files.trash_empty" : "files.empty")
                    }
                }
            KeySheet {
                id: keySheet
                title: win.t("keys.title")
                groups: [
                    { title: win.t("keys.group.move"), keys: [
                        { keys: ["↑", "↓"], text: win.t("files.key.choose") }, { keys: ["Enter"], text: win.t("files.key.open") },
                        { keys: ["⌫"], text: win.t("files.key.up") }, { keys: ["Alt", "←"], text: win.t("keys.back") },
                        { keys: ["Alt", "→"], text: win.t("keys.forward") }, { keys: [win.t("keys.type")], text: win.t("keys.search") } ] },
                    { title: win.t("keys.group.choose"), keys: [
                        { keys: ["Shift", "↑↓"], text: win.t("keys.several") }, { keys: ["Ctrl", "A"], text: win.t("files.menu.select_all") },
                        { keys: ["Esc"], text: win.t("keys.clear") }, { keys: ["Shift", "F10"], text: win.t("keys.menu") } ] },
                    { title: win.t("keys.group.files"), keys: [
                        { keys: ["Ctrl", "C"], text: win.t("files.menu.copy") }, { keys: ["Ctrl", "X"], text: win.t("files.menu.cut") },
                        { keys: ["Ctrl", "V"], text: win.t("files.menu.paste") }, { keys: ["F2"], text: win.t("files.menu.rename") },
                        { keys: [win.t("files.key.del")], text: win.t("files.menu.trash") }, { keys: ["Ctrl", "Shift", "N"], text: win.t("files.menu.new_folder") } ] },
                    { title: win.t("keys.group.view"), keys: [
                        { keys: ["Ctrl", "H"], text: win.t("files.menu.hidden_show") }, { keys: ["Ctrl", "1"], text: win.t("keys.list") },
                        { keys: ["Ctrl", "2"], text: win.t("keys.grid") }, { keys: ["F5"], text: win.t("keys.reload") },
                        { keys: ["F1"], text: win.t("keys.toggle") } ] }
                ]
            }
            }

            // ---- how many, what is going on, and the keys ----
            RowLayout {
                Layout.fillWidth: true
                spacing: Theme.gapLarge
                Note {
                    text: (win.shown.length === 1 ? win.t("files.item_one") : win.t("files.items", win.shown.length))
                          + (win.chosenCount > 0 ? "  ·  " + win.t("files.selected", win.chosenCount) : "")
                          + (win.busy > 0 ? "  ·  " + win.t("files.busy." + win.busyKind) : "")
                }
                Label {
                    Layout.fillWidth: true
                    text: win.message; color: Theme.c.primary; elide: Text.ElideRight
                    opacity: win.message !== "" ? 1 : 0
                    Behavior on opacity { NumberAnimation { duration: Theme.timeFade } }
                }
                Bubble { text: "󰌌"; inPanel: true; active: keySheet.shown; onClicked: keySheet.toggle() }
            }
        }

        PopupMenu { id: menu; onClosed: (win.view === "list" ? list : grid).forceActiveFocus() }
        AskName { id: ask; tr: win.t; onClosed: (win.view === "list" ? list : grid).forceActiveFocus() }
        PropsCard { id: props; tr: win.t; dateText: win.dateText; onClosed: (win.view === "list" ? list : grid).forceActiveFocus() }
    }

    // what is remembered for the next time: whether the keys' panel was open
    Settings {
        location: StandardPaths.writableLocation(StandardPaths.GenericStateLocation) + "/wabi/apps.ini"
        category: "wabifiles"
        property alias keys: keySheet.shown
    }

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
