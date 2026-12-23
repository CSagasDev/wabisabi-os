import QtQuick
import QtQuick.Effects
import QtQuick.Layouts
import Wabi
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import qs.components
import qs.services
import "../services/calc.js" as Calc

// the menu and the app launcher, in an island near the top of the monitor with focus.
//   menu: the entries of config/wabi/menu.tsv (the same file the rofi menu reads), with its submenus; typing searches
//         every entry, of every submenu. "›" = opens more.
//   wallpapers: the island stretches into the wallpapers' carousel (components/WallpaperView.qml); Esc goes back.
//   apps: the installed apps (their .desktop); typing searches name, kind, description and keywords; an account
//         ("2+2×3", "15% de 340") shows its result first, and Enter copies it.
// ↑ ↓ move · Enter or → opens (any row) · ← or Esc goes back (and closes from the first level) · a click outside closes.
// Motion: it comes in (fade + a short slide) and leaves the same way; the rows arrive one after the other; a submenu slides
// in from the side it goes to; the highlight slides between rows and its smile draws itself; a row pulses when opened;
// the island grows and shrinks smoothly while searching.
PanelWindow {
    id: win
    signal dismissed()
    signal modeChosen(string mode, string place)
    required property var openScreen
    property string mode: "menu"
    property string place: ""
    property string startAt: ""              // coming back (from the Hub): the highlight lands on the row that opened it
    function land() {
        if (startAt === "" || query !== "" || mode !== "menu") return;
        const here = menu.filter(e => e.place === place);
        const i = /^[0-9]+$/.test(startAt) ? Number(startAt) : here.findIndex(e => e.action.indexOf(startAt) >= 0);
        if (i >= 0 && i < here.length) { list.currentIndex = i; startAt = "" }
    }
    onRowsChanged: if (startAt !== "") Qt.callLater(land)
    screen: openScreen
    anchors { top: true; bottom: true; left: true; right: true }
    exclusionMode: ExclusionMode.Ignore
    color: "transparent"
    WlrLayershell.namespace: "wabi-launcher"
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.keyboardFocus: WlrKeyboardFocus.Exclusive

    readonly property string query: search.text.trim()

    // ---- the icons of the apps: Wabi's own ones are always a letter of the font, in the theme's color; another one without a
    // picture gets the one of its kind (the desktop file's categories) ----
    readonly property var ownGlyphs: ({ wabifiles: "󰉋", wabiview: "󰋩", wabitext: "󰈙" })
    readonly property var kindGlyphs: [["Settings", "󰒓"], ["TerminalEmulator", "󰆍"], ["WebBrowser", "󰖟"], ["Game", "󰊴"], ["AudioVideo", "󰎆"],
                                       ["Graphics", "󰋩"], ["Office", "󰈙"], ["Development", "󰅩"], ["Network", "󰖟"], ["System", "󰍛"]]
    function glyphFor(e) {
        if (ownGlyphs[e.id]) return ownGlyphs[e.id];
        const kinds = e.categories || [];
        for (const k of kindGlyphs) if (kinds.indexOf(k[0]) >= 0) return k[1];
        return "󰀻";
    }
    // pieces of other programs that nobody opens from here: they only show when they are searched
    readonly property var technical: ["footclient", "foot-server", "lstopo", "avahi-discover", "bssh", "bvnc", "qv4l2", "qvidcap", "cmake-gui"]

    // ---- the menu: config/wabi/menu.tsv → [{ place, icon, label, action }] ----
    property var menu: []
    FileView {
        path: System.config + "/menu.tsv"
        watchChanges: true; onFileChanged: reload()
        onLoaded: {
            const out = [];
            for (const line of text().split("\n")) {
                if (/^\s*(#|$)/.test(line)) continue;
                const p = line.split("|");
                if (p.length < 4) continue;
                out.push({ place: p[0].trim(), icon: p[1].trim(), label: p[2].trim(), action: p.slice(3).join("|").trim() });
            }
            win.menu = out;
        }
    }
    function has(key) { return I18n.strings[key] !== undefined }
    function menuRow(e) {
        if (e.action === "---") return { separator: true, title: has(e.label) ? I18n.t(e.label) : "" };
        const opens = e.action.startsWith(">") || e.action.startsWith("+");
        const detail = win.query !== "" && e.place !== "" ? I18n.t("menu." + e.place)
                     : (has(e.label + "_detail") ? I18n.t(e.label + "_detail") : "");
        return { icon: e.icon, image: "", text: I18n.t(e.label), detail: detail, trailing: opens ? "›" : "", run: () => win.runMenu(e) };
    }
    function runMenu(e) {
        if (e.action.startsWith(">")) { search.clear(); win.dir = 1; win.modeChosen("menu", e.action.slice(1)); return }
        // Apps changes the window in place; anything else runs once this window is gone (it may open its own)
        const cmd = e.action.replace(/^\+/, "").replace(/\$P/g, System.root);
        if (cmd.endsWith("/scripts/wabi-launcher")) { search.clear(); win.dir = 1; win.modeChosen("apps", ""); return }
        if (cmd.endsWith("/scripts/wabi-wallpapers")) { search.clear(); win.dir = 1; win.modeChosen("wallpapers", ""); return }
        if (cmd.endsWith("/scripts/wabi-clipboard")) { search.clear(); win.dir = 1; win.modeChosen("clipboard", ""); return }
        win.leave(() => System.run("source '" + System.root + "/scripts/wabi-common'; " + cmd));
    }

    // ---- the apps ----
    function appRows() {
        const q = win.query.toLowerCase();
        const rows = [];
        // an account first: its result, Enter copies it
        if (/[0-9]/.test(q) && /[-+*/x×÷^%√()]|de |of |sqrt|raíz|raiz/.test(q)) {
            const words = { sqrt: [I18n.base["calculator.fn_sqrt"], I18n.chosen["calculator.fn_sqrt"]],
                            of: [I18n.base["calculator.word_of"], I18n.chosen["calculator.word_of"]] };
            const r = Calc.evaluate(win.query, words);
            if (r.status === "ok")
                rows.push({ icon: "󰃬", image: "", text: "= " + Calc.display(r.text), detail: I18n.t("launcher.calc_copy"), trailing: "",
                            run: () => win.leave(() => Quickshell.execDetached(["wl-copy", "--", r.text])) });
        }
        const scored = [];
        for (const e of DesktopEntries.applications.values) {
            if (e.noDisplay || (q === "" && technical.indexOf(e.id) >= 0)) continue;
            const name = (e.name || "").toLowerCase();
            let score = 0;
            if (q === "") score = 1;
            else if (name.startsWith(q)) score = 4;
            else if (name.indexOf(q) >= 0) score = 3;
            else if (((e.genericName || "") + " " + (e.keywords || []).join(" ")).toLowerCase().indexOf(q) >= 0) score = 2;
            else if ((e.comment || "").toLowerCase().indexOf(q) >= 0) score = 1;
            if (score > 0) scored.push({ e: e, score: score });
        }
        scored.sort((a, b) => b.score - a.score || a.e.name.localeCompare(b.e.name));
        for (const s of scored.slice(0, 60)) {
            const e = s.e;
            rows.push({ icon: glyphFor(e), image: e.icon && !ownGlyphs[e.id] ? Quickshell.iconPath(e.icon, true) : "", text: e.name,
                        detail: e.genericName || e.comment || "", trailing: "",
                        run: () => win.leave(() => win.launch(e)) });
        }
        return rows;
    }

    // ---- the clipboard: what was copied, newest first (scripts/wabi-clipboard; cliphist keeps it) ----
    property var clips: []
    property bool clipsRead: false
    Process {
        id: clipList
        running: win.mode === "clipboard"
        command: [System.script("wabi-clipboard"), "list"]
        stdout: StdioCollector { onStreamFinished: { try { win.clips = JSON.parse(text) } catch (e) { win.clips = [] } win.clipsRead = true } }
    }
    function clipRows() {
        const q = win.query.toLowerCase();
        return clips.filter(c => q === "" || (c.image !== "" ? (I18n.t("clipboard.image") + " " + c.kind).toLowerCase() : c.text.toLowerCase()).indexOf(q) >= 0)
            .map(c => ({ id: c.id, icon: c.image !== "" ? "󰋩" : "󰅍", image: c.image !== "" ? "file://" + c.image : "",
                         text: c.image !== "" ? I18n.t("clipboard.image") + " " + c.dims : c.text.trim(),
                         detail: c.image !== "" ? c.kind + " · " + c.size : "", trailing: "",
                         run: () => win.leave(() => System.run(System.script("wabi-clipboard") + " copy " + c.id)) }));
    }
    // Supr: forget the highlighted one (it leaves the list at once; the highlight stays where it was)
    function forget() {
        if (mode !== "clipboard") return;
        const r = rows[list.currentIndex];
        if (!r || !r.id) return;
        const keep = list.currentIndex;
        System.run(System.script("wabi-clipboard") + " delete " + r.id);
        clips = clips.filter(c => c.id !== r.id);
        Qt.callLater(() => list.currentIndex = Math.min(keep, rows.length - 1));
    }

    // an app opens with the user's own configuration: in the test box this desktop runs with XDG_CONFIG_HOME pointing to
    // the project's config/ (for Wabi's scripts), and an app that inherited it made its files there (a new Brave profile…)
    function launch(e) {
        const cmd = e.runInTerminal ? ["foot", "-e"].concat(e.command) : e.command;
        Quickshell.execDetached(["env", "-u", "XDG_CONFIG_HOME"].concat(cmd));
    }

    readonly property var rows: {
        if (mode === "apps") return appRows();
        if (mode === "clipboard") return clipRows();
        const q = query.toLowerCase();
        const list = q === "" ? menu.filter(e => e.place === place)
                              : menu.filter(e => e.action !== "---" && I18n.t(e.label).toLowerCase().indexOf(q) >= 0);
        return list.map(e => menuRow(e));
    }
    function step(d) { list.step(d) }

    // opened straight into apps, wallpapers or the clipboard (Super+Space, the Hub…), not from the menu: going back
    // closes, so you return to where you were; from the menu, it goes back to the menu
    property bool direct: false
    Component.onCompleted: direct = mode !== "menu"
    readonly property bool backToMenu: (mode !== "menu" && !direct) || place !== ""
    function back() {
        if (query !== "") { search.clear(); return }
        if (backToMenu) { win.dir = -1; win.modeChosen("menu", ""); return }
        win.leave(null);
    }
    // Enter or a click: the row pulses, then it opens
    function activate() {
        const r = rows[list.currentIndex];
        if (!r || r.separator) return;
        list.pulse();
        later.fn = r.run; later.restart();
    }
    Timer { id: later; property var fn: null; interval: Theme.timeSwitch; onTriggered: if (fn) fn() }

    // ---- leaving: the island fades and goes up a little; what was chosen runs as it starts ----
    property bool leaving: false
    function leave(then) {
        if (leaving) return;
        leaving = true;
        if (then) then();
        island.opacity = 0; island.slide = -Theme.gapLarge;
        bye.restart();
    }
    Timer { id: bye; interval: Theme.timeFade; onTriggered: win.dismissed() }

    // ---- a submenu (or the apps) slides in from the side it goes to; the rows arrive one after the other ----
    property int dir: 0
    property bool cascading: true
    Timer { id: cascadeEnd; interval: Theme.timeFade * 3; running: true; onTriggered: win.cascading = false }
    function slideIn() {
        cascading = true; cascadeEnd.restart();
        list.shift = win.dir * Theme.gapLarge * 4; list.opacity = 0;
        Qt.callLater(() => { list.shift = 0; list.opacity = 1 });
    }
    onPlaceChanged: slideIn()
    // coming back from the carousel (which held the keyboard) the search takes it again, so ↑ ↓ and Enter work
    onModeChanged: { if (mode === "menu") direct = false; slideIn(); if (mode !== "wallpapers") Qt.callLater(() => search.focusIt()) }
    readonly property string greeting: {
        const h = Clock.now.getHours();
        return I18n.t(h < 12 ? "launcher.greet_morning" : h < 19 ? "launcher.greet_afternoon" : "launcher.greet_night");
    }

    // a click outside the island closes
    MouseArea { anchors.fill: parent; onClicked: win.leave(null) }

    // a soft shadow, so the island floats
    RectangularShadow {
        anchors.fill: island
        radius: island.radius; blur: Theme.lockMargin; spread: 0
        offset.y: Theme.gapMedium
        color: Qt.alpha("black", 0.35)
        opacity: island.opacity
    }

    Rectangle {
        id: island
        anchors.horizontalCenter: parent.horizontalCenter
        y: Math.round(parent.height * Theme.launcherTopRatio) + slide
        width: Math.min(win.mode === "wallpapers" ? Theme.wallPickerWidth : Theme.launcherWidth, parent.width - Theme.screenMargin * 2)
        Behavior on width { NumberAnimation { duration: Theme.timeFade; easing.type: Theme.easing } }
        height: content.implicitHeight + Theme.panelPadding * 2
        Behavior on height { NumberAnimation { duration: Theme.timeFade; easing.type: Theme.easing } }
        radius: Theme.radiusPanel
        color: Qt.alpha(Theme.c.surface, Theme.surfaceAlpha("panels"))
        border.width: Theme.borderWidth; border.color: Theme.lineIsland
        clip: true
        // it comes in: from a bit higher and transparent, in a moment
        property real slide: -Theme.gapLarge
        opacity: 0
        Component.onCompleted: { opacity = 1; slide = 0 }
        Behavior on opacity { NumberAnimation { duration: Theme.timeFade; easing.type: Theme.easing } }
        Behavior on slide { NumberAnimation { duration: Theme.timeFade; easing.type: Theme.easing } }
        MouseArea { anchors.fill: parent }
        // a breath of the primary at the top, so the island is not flat
        Rectangle {
            anchors { left: parent.left; right: parent.right; top: parent.top }
            height: Theme.sealSize * 3
            gradient: Gradient {
                GradientStop { position: 0; color: Qt.alpha(Theme.c.primary, 0.08) }
                GradientStop { position: 1; color: "transparent" }
            }
        }

        ColumnLayout {
            id: content
            anchors { left: parent.left; right: parent.right; top: parent.top; margins: Theme.panelPadding }
            spacing: Theme.gapLarge

            // ---- the seal, the name and a greeting · the time on the right ----
            RowLayout {
                Layout.fillWidth: true
                spacing: Theme.gapLarge
                Seal {}
                ColumnLayout {
                    spacing: 0
                    Label {
                        text: win.mode === "apps" ? I18n.t("launcher.apps") : win.mode === "wallpapers" ? I18n.t("wallpapers.title")
                            : win.mode === "clipboard" ? I18n.t("clipboard.title")
                            : (win.place === "" ? "wabi" : I18n.t("menu." + win.place))
                        strong: true; font.pixelSize: Theme.fontTitle
                    }
                    Note { text: win.backToMenu ? I18n.t("launcher.back") : win.greeting }
                }
                Item { Layout.fillWidth: true }
                ColumnLayout {
                    spacing: 0
                    Label { Layout.alignment: Qt.AlignRight; text: Clock.time; strong: true }
                    Note { Layout.alignment: Qt.AlignRight; text: Clock.date }
                }
            }

            // ---- the prompt ----
            RowLayout {
                visible: win.mode !== "wallpapers"
                Layout.fillWidth: true
                spacing: Theme.gapMedium
                Label { text: Theme.promptSymbol; color: Theme.c.primary; strong: true; font.pixelSize: Theme.fontSub }
                SearchField {
                    id: search
                    Layout.fillWidth: true
                    icon: ""
                    hint: I18n.t(win.mode === "apps" ? "launcher.search_apps" : win.mode === "clipboard" ? "launcher.search_clipboard" : "launcher.search_menu")
                    onAccepted: win.activate()
                    onMoved: d => win.step(d)
                    onEscaped: win.back()
                    onBackAtStart: if (win.backToMenu) win.back()      // ← goes back where there is a back (not closing)
                    onForwardAtEnd: win.activate()          // → opens any row, like Enter (not only the ones with ›)
                    onDeleteAtEnd: win.forget()
                    // opened straight into the carousel (Hub, its shortcut), the keys are the carousel's, not this hidden field's
                    Component.onCompleted: if (win.mode !== "wallpapers") focusIt()
                }
            }

            // ---- the list: the highlight slides under the chosen row ----
            PickList {
                id: list
                visible: win.mode !== "wallpapers"
                Layout.fillWidth: true
                Layout.preferredHeight: implicitHeight
                rows: win.rows
                match: win.query
                cascading: win.cascading
                Behavior on shift { NumberAnimation { duration: Theme.timeFade; easing.type: Theme.easing } }
                Behavior on opacity { NumberAnimation { duration: Theme.timeFade; easing.type: Theme.easing } }
                onActivated: win.activate()
            }
            Note { visible: win.mode !== "wallpapers" && win.rows.length === 0 && (win.mode !== "clipboard" || win.clipsRead)
                   text: I18n.t(win.mode === "clipboard" && win.query === "" ? "clipboard.empty" : "launcher.nothing") }

            // ---- the wallpapers: the carousel, inside the same island ----
            Loader {
                active: win.mode === "wallpapers"
                visible: active
                Layout.fillWidth: true
                sourceComponent: WallpaperView { closes: !win.backToMenu; onEscaped: win.back() }
                onLoaded: { item.focusIt(); Qt.callLater(() => { if (item) item.focusIt() }) }
            }

            // ---- the keys, drawn as keys ----
            Row {
                visible: win.mode !== "wallpapers"
                Layout.alignment: Qt.AlignHCenter
                spacing: Theme.gapSmall
                Keycap { text: "↑" } Keycap { text: "↓" }
                Note { anchors.verticalCenter: parent.verticalCenter; text: I18n.t("launcher.key_choose") + "   " }
                Keycap { text: "Enter" }
                Note { anchors.verticalCenter: parent.verticalCenter; text: I18n.t(win.mode === "clipboard" ? "clipboard.key_copy" : "launcher.key_open") + "   " }
                Keycap { visible: win.mode === "clipboard"; text: I18n.t("clipboard.key_delete_cap") }
                Note { visible: win.mode === "clipboard"; anchors.verticalCenter: parent.verticalCenter; text: I18n.t("clipboard.key_delete") + "   " }
                Keycap { text: "Esc" }
                Note { anchors.verticalCenter: parent.verticalCenter; text: I18n.t(win.backToMenu ? "launcher.key_back" : "launcher.key_close") }
            }
        }
    }
}
