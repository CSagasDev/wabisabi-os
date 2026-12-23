import QtQuick
import QtQuick.Layouts
import Quickshell.Io
import Wabi
import qs.services

// Hub ▸ Settings ▸ Keyboard: the layout (scripts/wabi-keyboard) and every shortcut of Wabi, read from
// config/wabi/shortcuts.tsv (the same file Hyprland binds them from), with the keys drawn as keys. A click on one opens
// its editor: the modifiers on or off and the key; a combination another shortcut already has is not saved
// (scripts/wabi-shortcut set; Wabi reloads Hyprland, the test only saves).
ColumnLayout {
    id: page
    spacing: Theme.gapLarge
    property var shortcuts: []               // [{ line, mods: ["MOD", "SHIFT"], key: "Q", what, combo: "MOD + SHIFT + Q" }]
    readonly property var modOrder: ["MOD", "CTRL", "ALT", "SHIFT"]
    FileView {
        path: System.config + "/shortcuts.tsv"
        watchChanges: true; onFileChanged: reload()
        onLoaded: {
            const out = [];
            text().split("\n").forEach((line, i) => {
                if (/^\s*(#|$)/.test(line)) return;
                const f = line.split("|").map(x => x.trim());
                if (f.length < 2) return;
                const parts = f[0].split("+").map(k => k.trim()).filter(k => k !== "");
                const mods = parts.filter(k => page.modOrder.indexOf(k.toUpperCase()) >= 0).map(k => k.toUpperCase());
                const key = parts.filter(k => page.modOrder.indexOf(k.toUpperCase()) < 0).join(" + ");
                out.push({ line: i + 1, mods: mods, key: key, what: I18n.t(f[1]), combo: page.combo(mods, key) });
            });
            page.shortcuts = out;
        }
    }
    // the same order always (Super, Ctrl, Alt, Shift), so two equal combinations compare equal
    function combo(mods, key) { return page.modOrder.filter(m => mods.indexOf(m) >= 0).concat([key.toUpperCase()]).join(" + ") }
    // how a key is drawn
    function pretty(k) {
        const names = { MOD: "Super", SHIFT: "Shift", CTRL: "Ctrl", ALT: "Alt", RETURN: "Enter", SPACE: I18n.t("hub.keyboard.space"),
                        LEFT: "←", RIGHT: "→", UP: "↑", DOWN: "↓", ESCAPE: "Esc", XF86CALCULATOR: I18n.t("shortcuts.key_calculator") };
        return names[k.toUpperCase()] || (k.length === 1 ? k.toUpperCase() : k);
    }
    // what is typed in the key field → how Hyprland names it
    function normal(k) {
        const t = k.trim();
        const names = { enter: "RETURN", "return": "RETURN", space: "SPACE", espacio: "SPACE", esc: "Escape", escape: "Escape",
                        "←": "left", "→": "right", "↑": "up", "↓": "down", izquierda: "left", derecha: "right", arriba: "up", abajo: "down" };
        return names[t.toLowerCase()] || (t.length === 1 ? t.toUpperCase() : t);
    }

    // ---- editing one ----
    property int editing: -1                 // its line
    property var draftMods: []
    property string draftKey: ""
    readonly property string draft: draftKey === "" ? "" : combo(draftMods, normal(draftKey))
    readonly property var clash: draft === "" ? null : shortcuts.find(x => x.line !== editing && x.combo === draft) || null
    function edit(s) { editing = editing === s.line ? -1 : s.line; draftMods = s.mods.slice(); draftKey = s.key }
    function toggleMod(m) { const i = draftMods.indexOf(m); draftMods = i >= 0 ? draftMods.filter(x => x !== m) : draftMods.concat([m]) }
    function save() {
        if (draft === "" || clash) return;
        const keys = page.modOrder.filter(m => draftMods.indexOf(m) >= 0).concat([normal(draftKey)]).join(" + ");
        System.run(System.script("wabi-shortcut") + " set " + editing + " '" + keys + "'");
        editing = -1;
    }

    readonly property var layouts: [
        { value: "us", label: I18n.t("hub.keyboard.us") }, { value: "latam", label: I18n.t("hub.keyboard.latam") },
        { value: "es", label: I18n.t("hub.keyboard.es") }, { value: "us intl", label: I18n.t("hub.keyboard.us_intl") }
    ]
    readonly property string current: ((Config.value("xkb_layout", "us") || "us") + " " + (Config.value("xkb_variant", "") || "")).trim()

    Title { text: I18n.t("hub.page.keyboard") }
    SettingCard {
        title: I18n.t("hub.keyboard.layout"); detail: I18n.t("hub.keyboard.layout_detail")
        Segmented {
            options: page.layouts
            current: page.current
            onChosen: v => System.run(System.script("wabi-keyboard") + " " + v)
        }
    }
    SettingCard {
        title: I18n.t("hub.keyboard.shortcuts"); detail: I18n.t("hub.keyboard.shortcuts_edit")
        Repeater {
            model: page.shortcuts
            ColumnLayout {
                id: row
                required property var modelData
                readonly property bool open: page.editing === modelData.line
                Layout.fillWidth: true
                spacing: Theme.gapSmall
                Item {               // the shortcut: what it does and its keys; a click opens its editor
                    Layout.fillWidth: true; implicitHeight: Theme.controlHeight
                    Rectangle { anchors.fill: parent; radius: Theme.radiusControl; color: row.open ? Theme.fillSelected : (hover.containsMouse ? Theme.fill : "transparent")
                                Behavior on color { ColorAnimation { duration: Theme.timeSwitch } } }
                    RowLayout {
                        anchors { fill: parent; leftMargin: Theme.controlMarginSmall; rightMargin: Theme.controlMarginSmall }
                        spacing: Theme.gapLarge
                        Label { text: row.modelData.what; Layout.fillWidth: true; elide: Text.ElideRight; color: row.open || hover.containsMouse ? Theme.c.primary : Theme.c.text }
                        Row {
                            spacing: Theme.gapSmall
                            Repeater { model: row.modelData.mods.concat([row.modelData.key]); Keycap { required property string modelData; text: page.pretty(modelData) } }
                        }
                    }
                    Smile { visible: hover.containsMouse || row.open; radius: Theme.radiusControl }
                    MouseArea { id: hover; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: page.edit(row.modelData) }
                }
                RowLayout {          // its editor: the modifiers on or off, the key, save
                    visible: row.open
                    Layout.fillWidth: true; Layout.leftMargin: Theme.controlMarginSmall
                    spacing: Theme.gapSmall
                    Repeater {
                        model: page.modOrder
                        Button { required property string modelData; text: page.pretty(modelData); active: page.draftMods.indexOf(modelData) >= 0; onClicked: page.toggleMod(modelData) }
                    }
                    Label { text: "+"; color: Theme.c.text_dim }
                    SearchField {
                        passEscape: true
                        Layout.preferredWidth: Theme.sliderWidth / 2 + Theme.sealSize
                        icon: "󰌌"; hint: I18n.t("hub.keyboard.key_hint")
                        text: row.open ? page.draftKey : ""
                        onTextChanged: if (row.open) page.draftKey = text
                        onAccepted: page.save()
                        onEscaped: page.editing = -1
                    }
                    Item { Layout.fillWidth: true }
                    Button { text: I18n.t("hub.keyboard.save"); active: page.draft !== "" && !page.clash; onClicked: page.save() }
                    Button { text: I18n.t("hub.keyboard.cancel"); onClicked: page.editing = -1 }
                }
                Label {
                    visible: row.open && !!page.clash
                    Layout.leftMargin: Theme.controlMarginSmall
                    text: page.clash ? I18n.t("hub.keyboard.clash", page.clash.what) : ""
                    color: Theme.amber
                }
            }
        }
    }
}
