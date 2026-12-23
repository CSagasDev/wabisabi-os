import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Hyprland
import Wabi
import qs.components
import qs.services

// the Hub window: the pages on the left, in sections, with the menu's flavor (seal, prompt, the highlight that slides);
// the chosen page on the right, which comes in from the side when it changes. The search also looks at what each page
// holds. ↑ ↓ move through the pages (and open them) · Enter opens · Esc goes up a level: from a field of the page to the
// list, then clears the search, then back to the menu (if it came from there; if not, it closes) · ← on the empty search
// goes back to the menu, with the highlight on the row that opened the Hub.
// A normal window: it moves, goes to Alt+Tab and closes like any other (Super+Q, Esc).
FloatingWindow {
    id: win
    property string mode: "personal"     // "personal" (Personalize) · "system" (Settings)
    property string page: "theme"
    signal pageChosen(string page)
    signal modeChosen(string mode)
    signal dismissed()
    property bool fromMenu: false            // opened from the menu: Esc goes back to it
    function toMenu() { System.run(System.script("wabi-menu") + " '' 'wabi-hub " + win.mode + "'"); win.dismissed() }
    function back() { win.fromMenu ? win.toMenu() : win.dismissed() }
    title: I18n.t(mode === "personal" ? "hub.title_personal" : "hub.title_system")
    implicitWidth: Theme.hubWidth
    implicitHeight: Theme.hubHeight
    // a window like the apps: its see-through is that of "Windows" (more opaque while it has the focus, more see-through when
    // you go to another one). In Wabi Hyprland gives it, to every window; in test mode (inside Omarchy, whose Hyprland
    // does not read Wabi's theme) the Hub gives it to itself, so it can be seen while you adjust it.
    readonly property bool focused: !!Hyprland.activeToplevel && Hyprland.activeToplevel.title === win.title
    readonly property real windowOpacity: System.test ? (focused ? Theme.windowActive : Theme.windowInactive) : 1
    color: Qt.alpha(Theme.c.surface, windowOpacity)
    onClosed: win.dismissed()

    // not built yet: "legacy" opens the old screen for now (rofi or a terminal program), so nothing is lost (↗);
    // "soon" is only listed (so the Hub shows where it is going). "section" starts a group (its small title).
    // by priority: what is used most goes first
    readonly property var personalPages: [
        { section: "look" }, { id: "wallpaper", icon: "󰸉" }, { id: "theme", icon: "󰏘" }, { id: "glass", icon: "󰂵" }, { id: "cursor", icon: "󰇀" },
        { section: "desktop" }, { id: "bar", icon: "󰕮" }, { id: "lockstyle", icon: "󰌾" }
    ]
    readonly property var systemPages: [
        { section: "connections" }, { id: "network", icon: "󰖩" }, { id: "bluetooth", icon: "󰂯" },
        { section: "device" }, { id: "sound", icon: "󰕾" }, { id: "displays", icon: "󰍹" }, { id: "energy", icon: "󰂄" },
        { id: "workspaces", icon: "󰍺" },
        { id: "keyboard", icon: "󰌌" },
        { section: "timelang" }, { id: "datetime", icon: "󰃭" }, { id: "language", icon: "󰗊" },
        { section: "security" }, { id: "security", icon: "󰒃" },
        { section: "system" }, { id: "system", icon: "󰒓" }
    ]
    readonly property var pages: mode === "personal" ? personalPages : systemPages
    function label(p) { return I18n.t("hub.page." + p.id) }
    readonly property string query: search.text.trim().toLowerCase()
    readonly property var shownPages: query === "" ? pages
        : pages.filter(p => !p.section && (label(p) + " " + I18n.t("hub.keys." + p.id)).toLowerCase().indexOf(query) >= 0)
    readonly property var rows: shownPages.map(p => p.section ? { separator: true, title: I18n.t("hub.section." + p.section) } : {
        icon: p.icon, text: label(p),
        detail: p.soon ? I18n.t("hub.soon") : (p.legacy ? I18n.t("hub.legacy") : I18n.t("hub.detail." + p.id)),
        trailing: p.legacy ? "↗" : ""
    })
    // the highlight sits on the open page
    function syncList() { const i = shownPages.findIndex(p => p.id === win.page); if (i >= 0) list.currentIndex = i }
    onRowsChanged: Qt.callLater(syncList)
    onPageChanged: syncList()
    function choose(id) { win.page = id; win.pageChosen(id) }
    function open(i) {
        const p = shownPages[i];
        if (!p || p.section || p.soon) return;
        list.pulse();
        p.legacy ? System.run(p.legacy) : choose(p.id);
    }
    // ↑ ↓ open the page they land on (not the old screens: those only with Enter or a click)
    function step(d) {
        list.step(d);
        const p = shownPages[list.currentIndex];
        if (p && !p.section && !p.soon && !p.legacy) choose(p.id);
    }

    Item {
        id: shell
        anchors.fill: parent
        opacity: win.windowOpacity          // like Hyprland: the whole window, text included
        focus: true
        Keys.onEscapePressed: win.back()
        Keys.onPressed: e => { if (e.key === Qt.Key_F && (e.modifiers & Qt.ControlModifier)) { search.focusIt(); e.accepted = true } }

        // it comes in: the content appears and rises a little when the window opens
        Item {
            id: enterBox
            anchors.fill: parent
            property real rise: Theme.gapLarge
            transform: Translate { y: enterBox.rise }
            opacity: 0
            Component.onCompleted: { opacity = 1; rise = 0 }
            Behavior on opacity { NumberAnimation { duration: Theme.timeFade; easing.type: Theme.easing } }
            Behavior on rise { NumberAnimation { duration: Theme.timeFade; easing.type: Theme.easing } }

            // a breath of the primary at the top, like the menu
            Rectangle {
                anchors { left: parent.left; right: parent.right; top: parent.top }
                height: Theme.sealSize * 3
                gradient: Gradient {
                    GradientStop { position: 0; color: Qt.alpha(Theme.c.primary, 0.06) }
                    GradientStop { position: 1; color: "transparent" }
                }
            }

            // ---- the pages ----
            ColumnLayout {
                id: sidebar
                width: Theme.hubSidebarWidth
                anchors { top: parent.top; bottom: parent.bottom; left: parent.left; margins: Theme.panelPadding }
                spacing: Theme.gapMedium
                RowLayout {          // the seal, the name and what this is
                    spacing: Theme.gapLarge
                    Layout.bottomMargin: Theme.gapSmall
                    Seal {}
                    ColumnLayout {
                        spacing: 0
                        Label { text: win.title; strong: true; font.pixelSize: Theme.fontTitle }
                        Note { text: I18n.t(win.mode === "personal" ? "hub.subtitle_personal" : "hub.subtitle_system") }
                    }
                }
                RowLayout {          // the prompt
                    Layout.fillWidth: true
                    spacing: Theme.gapMedium
                    Label { text: Theme.promptSymbol; color: Theme.c.primary; strong: true; font.pixelSize: Theme.fontSub }
                    SearchField {
                        id: search
                        Layout.fillWidth: true
                        icon: ""; hint: I18n.t("hub.search")
                        onAccepted: win.open(list.currentIndex)
                        onMoved: d => win.step(d)
                        onEscaped: search.text !== "" ? search.clear() : win.back()
                        onBackAtStart: win.toMenu()
                    }
                }
                PickList {
                    id: list
                    Layout.fillWidth: true; Layout.fillHeight: true
                    capped: false; followMouse: false
                    rows: win.rows
                    match: search.text.trim()
                    onActivated: i => win.open(i)
                }
                Note { visible: win.rows.length === 0; text: I18n.t("hub.nothing_found"); Layout.fillWidth: true; wrapMode: Text.WordWrap }
                RowLayout {          // back to the menu · the other side (Personalize ⇄ Settings)
                    Layout.fillWidth: true
                    Label {
                        text: I18n.t("hub.go_menu")
                        color: toMenu.containsMouse ? Theme.c.primary : Theme.c.text_dim
                        Behavior on color { ColorAnimation { duration: Theme.timeSwitch } }
                        MouseArea { id: toMenu; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                                    onClicked: win.toMenu() }
                    }
                    Item { Layout.fillWidth: true }
                    Label {
                        text: I18n.t(win.mode === "personal" ? "hub.go_system" : "hub.go_personal")
                        color: other.containsMouse ? Theme.c.primary : Theme.c.text_dim
                        Behavior on color { ColorAnimation { duration: Theme.timeSwitch } }
                        MouseArea { id: other; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                                    onClicked: win.modeChosen(win.mode === "personal" ? "system" : "personal") }
                    }
                }
            }
            Rectangle {
                x: sidebar.x + sidebar.width + Theme.panelPadding
                width: Theme.borderWidth; height: parent.height
                color: Theme.lineIsland
            }

            // ---- the chosen page: it comes in from the right when it changes ----
            Flickable {
                id: pageView
                anchors { left: sidebar.right; leftMargin: Theme.panelPadding + Theme.borderWidth; right: parent.right; top: parent.top; bottom: parent.bottom }
                contentHeight: pageLoader.implicitHeight + Theme.hubPagePadding * 2
                clip: true
                boundsBehavior: Flickable.StopAtBounds
                Loader {
                    id: pageLoader
                    x: Theme.hubPagePadding + slide; y: Theme.hubPagePadding
                    width: pageView.width - Theme.hubPagePadding * 2
                    property real slide: 0
                    Behavior on slide { NumberAnimation { duration: Theme.timeFade; easing.type: Theme.easing } }
                    Behavior on opacity { NumberAnimation { duration: Theme.timeFade; easing.type: Theme.easing } }
                    // a level up: Esc in a field of the page (or with the focus left in the page) gives the keys back to the
                    // list; typing there too goes on in the search
                    Keys.onEscapePressed: search.focusIt()
                    Keys.onPressed: e => {
                        if (e.text !== "" && e.text >= " " && !(e.modifiers & (Qt.ControlModifier | Qt.AltModifier | Qt.MetaModifier))) {
                            search.focusIt(); search.text += e.text; e.accepted = true;
                        }
                    }
                    sourceComponent: ({ wallpaper: appearance, theme: appearance, glass: appearance, bar: appearance, lockstyle: lockPage,
                                        security: lockPage, datetime: dateTime, language: language, displays: displays,
                                        workspaces: workspaces, sound: sound, network: network, bluetooth: bluetooth,
                                        keyboard: keyboard, system: system, cursor: cursor, energy: energy })[win.page] || appearance
                    onSourceComponentChanged: {
                        pageView.contentY = 0;
                        slide = Theme.gapLarge * 3; opacity = 0;
                        Qt.callLater(() => { slide = 0; opacity = 1 });
                    }
                }
            }
            Component { id: appearance; PageAppearance { part: ["wallpaper", "theme", "glass", "bar"].indexOf(win.page) >= 0 ? win.page : "wallpaper" } }
            Component { id: dateTime; PageDateTime {} }
            Component { id: language; PageLanguage {} }
            Component { id: lockPage; PageLock { part: win.page === "security" ? "mode" : "style" } }
            Component { id: displays; PageDisplays {} }
            Component { id: workspaces; PageWorkspaces {} }
            Component { id: sound; PageSound {} }
            Component { id: network; PageNetwork {} }
            Component { id: bluetooth; PageBluetooth {} }
            Component { id: keyboard; PageKeyboard {} }
            Component { id: system; PageSystem {} }
            Component { id: cursor; PageCursor {} }
            Component { id: energy; PageEnergy {} }
        }
    }
    Component.onCompleted: { syncList(); search.focusIt() }
}
