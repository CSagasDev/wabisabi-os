import QtQuick
import QtQuick.Effects
import QtQuick.Layouts
import Wabi
import Quickshell.Io
import qs.services

// Hub ▸ Personalize, in pages (part): "wallpaper" the wallpaper and its folders · "theme" style, palette, colors,
// prompt and cursor ·
// "glass" transparency and blur, and the windows · "bar" the bar.
// Hub ▸ Appearance (before): the colors (from the wallpaper), transparency and blur (in general and per element) and the bar.
// Everything is written with scripts/wabi-theme into the user's theme.json; the desktop and the apps follow at once.
ColumnLayout {
    id: page
    spacing: Theme.gapLarge
    property string part: "wallpaper"
    readonly property var elements: ["bar", "panels", "notifications", "widgets"]
    property string dirMessage: ""       // why a folder could not be added

    // a slider sends many values: the file is written a moment after the last one
    property var pending: ({})
    function setLater(key, value) { pending[key] = value; writer.restart() }
    function setNow(key, value) { System.run(System.script("wabi-theme") + " set " + key + " " + JSON.stringify(value)) }
    Timer {
        id: writer; interval: 150
        onTriggered: { for (const k in page.pending) page.setNow(k, page.pending[k]); page.pending = {} }
    }

    readonly property real averageOpacity: elements.reduce((t, e) => t + Theme.surfaceAlpha(e), 0) / elements.length
    readonly property bool allBlur: elements.every(e => Theme.surfaceBlur(e))
    // without blur, under 80 % what is behind gets in the way of the text
    readonly property bool hardToRead: elements.some(e => !Theme.surfaceBlur(e) && Theme.surfaceAlpha(e) < 0.8)

    readonly property var palettes: Object.keys(Theme.d.paletteList || {}).filter(k => !k.startsWith("_"))

    Title { text: I18n.t("hub.page." + page.part) }

    SettingCard {
        visible: page.part === "theme" && (Theme.d.styleNames || []).length > 1          // only the base one: nothing to choose
        title: I18n.t("hub.style.title"); detail: I18n.t("hub.style.detail")
        Flow {
            Layout.fillWidth: true; spacing: Theme.gapLarge
            Repeater {
                model: Theme.d.styleNames || ["cristal"]
                StyleCard { required property string modelData; name: modelData; onChosen: page.setNow("style", modelData) }
            }
        }
    }
    SettingCard {
        visible: page.part === "theme" && page.palettes.length > 0                       // none made: the colors are the wallpaper's
        title: I18n.t("hub.palette.title"); detail: I18n.t("hub.palette.detail")
        Flow {
            Layout.fillWidth: true; spacing: Theme.gapLarge
            PaletteCard { name: "wallpaper"; colors: Theme.d.wallpaperColors || ({}); onChosen: page.setNow("palette", "wallpaper") }
            Repeater {
                model: page.palettes
                PaletteCard { required property string modelData; name: modelData; colors: Theme.d.paletteList[modelData].colors; onChosen: page.setNow("palette", modelData) }
            }
        }
    }
    SettingCard {
        visible: page.part === "theme"
        title: I18n.t("hub.colors.title"); detail: I18n.t("hub.colors.detail")
        Row {
            spacing: Theme.gap
            Repeater {
                model: ["primary", "surface", "container", "container_high", "text", "text_dim", "outline"]
                Rectangle {
                    required property string modelData
                    width: Theme.swatch; height: Theme.swatch; radius: Theme.swatch / 2
                    color: Theme.c[modelData]
                    border.width: Theme.borderWidth; border.color: Theme.lineIsland
                }
            }
        }
        SettingRow {
            label: I18n.t("hub.colors.strength"); detail: I18n.t("hub.colors.strength_detail")
            Segmented {
                options: [{ value: "vivid", label: I18n.t("hub.colors.vivid") }, { value: "soft", label: I18n.t("hub.colors.soft") }]
                current: Theme.colorStrength
                onChosen: v => page.setNow("colorStrength", v)
            }
        }
        // how much of the wallpaper's color the backgrounds carry (shades.tint, up to 30 %); a fixed palette keeps its own
        SettingRow {
            label: I18n.t("hub.colors.tint")
            detail: I18n.t(Theme.paletteName === "wallpaper" ? "hub.colors.tint_detail" : "hub.colors.tint_fixed")
            Row {
                id: tintRow
                property real dragging: -1
                readonly property real shown: dragging >= 0 ? dragging : Theme.tint
                spacing: Theme.gapMedium
                enabled: Theme.paletteName === "wallpaper"
                opacity: enabled ? 1 : 0.4
                Slider {
                    width: Theme.sliderWidth; anchors.verticalCenter: parent.verticalCenter
                    value: tintRow.shown / 0.3
                    onMoved: v => { tintRow.dragging = Math.round(v * 30) / 100; page.setLater("shades.tint", tintRow.dragging); tintSettle.restart() }
                }
                Label {
                    width: Theme.valueWidth; anchors.verticalCenter: parent.verticalCenter
                    horizontalAlignment: Text.AlignRight
                    text: Math.round(tintRow.shown * 100) + " %"
                }
                Timer { id: tintSettle; interval: 600; onTriggered: tintRow.dragging = -1 }
            }
        }
        SettingRow {
            label: I18n.t("hub.prompt.title"); detail: I18n.t("hub.prompt.detail")
            Segmented {
                options: ["❯", "›", "»", "➜", "✦", "◆", "○", "λ", "$"].map(x => ({ value: x, label: x }))
                current: Theme.promptSymbol
                onChosen: v => page.setNow("prompt.symbol", v)
            }
        }
    }

    SettingCard {
        visible: page.part === "wallpaper"
        title: I18n.t("hub.wallpaper.current"); detail: I18n.t("wallpapers.hint")
        RowLayout {
            Layout.fillWidth: true
            spacing: Theme.gapLarge
            Item {             // the wallpaper in use, in small, with rounded corners
                implicitWidth: Theme.lockThumbWidth; implicitHeight: Theme.lockThumbHeight
                Image {
                    id: wallNow; anchors.fill: parent; visible: false
                    source: Wallpaper.url
                    fillMode: Image.PreserveAspectCrop; cache: false; asynchronous: true
                    sourceSize: Qt.size(Theme.lockThumbWidth * 2, Theme.lockThumbHeight * 2)
                }
                Rectangle { id: wallMask; anchors.fill: parent; radius: Theme.radiusCard; visible: false; layer.enabled: true }
                MultiEffect { anchors.fill: parent; source: wallNow; maskEnabled: true; maskSource: wallMask; maskThresholdMin: 0.5; maskSpreadAtMin: 1.0 }
                Rectangle { anchors.fill: parent; radius: Theme.radiusCard; color: "transparent"; border.width: Theme.borderWidth; border.color: Theme.lineIsland }
            }
            ColumnLayout {
                Layout.fillWidth: true
                spacing: Theme.gapMedium
                Detail { text: I18n.t("hub.wallpaper.explain"); Layout.fillWidth: true }
                Button { text: I18n.t("hub.wallpaper.choose"); active: true; onClicked: System.run(System.script("wabi-wallpapers")) }
            }
        }
    }
    SettingCard {
        visible: page.part === "wallpaper"
        title: I18n.t("hub.walldirs.title"); detail: I18n.t("hub.walldirs.detail")
        SettingRow { label: "Wabi"; detail: I18n.t("hub.walldirs.factory") }
        Repeater {
            model: Config.wallpaperDirs
            SettingRow {
                required property string modelData
                label: modelData
                Button {
                    text: I18n.t("hub.walldirs.remove"); danger: true
                    onClicked: System.run(System.script("wabi-wallpaper-dirs") + " remove '" + modelData.replace(/'/g, "'\\''") + "'")
                }
            }
        }
        RowLayout {
            Layout.fillWidth: true; Layout.topMargin: Theme.gapSmall
            spacing: Theme.gap
            SearchField {
                passEscape: true
                id: newDir
                Layout.fillWidth: true
                icon: "󰉋"; hint: I18n.t("hub.walldirs.hint")
                onAccepted: addDir.add()
            }
            Button { id: addDir; text: I18n.t("hub.walldirs.add"); onClicked: add()
                function add() {
                    if (newDir.text.trim() === "") return;
                    adder.command = [System.script("wabi-wallpaper-dirs"), "add", newDir.text.trim()];
                    adder.running = true;
                }
            }
        }
        Label { visible: page.dirMessage !== ""; text: page.dirMessage; color: Theme.amber; wrapMode: Text.WordWrap; Layout.fillWidth: true }
        Note { text: I18n.t("hub.walldirs.also"); Layout.fillWidth: true; wrapMode: Text.WordWrap }
        Process {
            id: adder
            stdout: StdioCollector { onStreamFinished: page.dirMessage = text.trim() }
            onExited: code => { if (code === 0) { newDir.clear(); page.dirMessage = "" } }
        }
    }

    SettingCard {
        visible: page.part === "glass"
        title: I18n.t("hub.glass.title"); detail: I18n.t("hub.glass.detail")
        GlassHeader {}
        GlassRow {
            label: I18n.t("hub.glass.all"); strongLabel: true
            value: page.averageOpacity; blur: page.allBlur
            onOpacityMoved: v => page.setLater("surfaces.opacity", v)
            onBlurToggled: page.setNow("surfaces.blur", !page.allBlur)
        }
        Rectangle { Layout.fillWidth: true; implicitHeight: Theme.borderWidth; color: Theme.lineIsland }
        Repeater {
            model: page.elements
            GlassRow {
                required property string modelData
                label: I18n.t("hub.element." + modelData)
                value: Theme.surfaceAlpha(modelData); blur: Theme.surfaceBlur(modelData)
                onOpacityMoved: v => page.setLater("surfaces." + modelData + ".opacity", v)
                onBlurToggled: page.setNow("surfaces." + modelData + ".blur", !Theme.surfaceBlur(modelData))
            }
        }
        Note { text: I18n.t("hub.glass.all_note"); Layout.fillWidth: true; wrapMode: Text.WordWrap }
        Note { text: I18n.t("hub.hyprland_note"); Layout.fillWidth: true; wrapMode: Text.WordWrap }
        Label {
            visible: page.hardToRead
            text: I18n.t("hub.glass.warning"); color: Theme.amber
            wrapMode: Text.WordWrap; Layout.fillWidth: true
        }
    }

    SettingCard {
        visible: page.part === "glass"
        title: I18n.t("hub.windows.title"); detail: I18n.t("hub.windows.detail")
        GlassHeader { showBlur: false }
        GlassRow {
            label: I18n.t("hub.windows.active"); showBlur: false; minimum: 0.6
            value: Theme.windowActive
            onOpacityMoved: v => page.setLater("windows.active", v)
        }
        GlassRow {
            label: I18n.t("hub.windows.inactive"); showBlur: false; minimum: 0.6
            value: Theme.windowInactive
            onOpacityMoved: v => page.setLater("windows.inactive", v)
        }
        // quick choices: opaque · subtle (like Omarchy) · glass
        Row {
            spacing: Theme.gapSmall
            Repeater {
                model: [{ key: "opaque", a: 1.0, i: 1.0 }, { key: "subtle", a: 0.98, i: 0.94 }, { key: "glass", a: 0.85, i: 0.75 }]
                Button {
                    required property var modelData
                    text: I18n.t("hub.windows." + modelData.key)
                    active: Math.abs(Theme.windowActive - modelData.a) < 0.005 && Math.abs(Theme.windowInactive - modelData.i) < 0.005
                    onClicked: { page.setNow("windows.active", modelData.a); page.setNow("windows.inactive", modelData.i) }
                }
            }
        }
        Note { text: I18n.t("hub.hyprland_note"); Layout.fillWidth: true; wrapMode: Text.WordWrap }
    }

    SettingCard {
        visible: page.part === "bar"
        title: I18n.t("hub.bar.title")
        SettingRow {
            label: I18n.t("hub.bar.position")
            Segmented {
                options: [{ value: "top", label: I18n.t("hub.bar.top") }, { value: "bottom", label: I18n.t("hub.bar.bottom") }]
                current: Theme.barPosition
                onChosen: v => page.setNow("bar.position", v)
            }
        }
        SettingRow {
            label: I18n.t("hub.bar.floating"); detail: I18n.t("hub.bar.floating_detail")
            Toggle { active: Theme.barFloating; onClicked: page.setNow("bar.floating", !Theme.barFloating) }
        }
        SettingRow {
            label: I18n.t("hub.bar.numbers"); detail: I18n.t("hub.bar.numbers_detail")
            Toggle { active: Theme.wsNumbers; onClicked: page.setNow("bar.workspaceNumbers", !Theme.wsNumbers) }
        }
        SettingRow {
            visible: Claude.ownImage !== ""            // with only the generic one there is nothing to choose
            label: I18n.t("hub.bar.agent"); detail: I18n.t(Claude.installed ? "hub.bar.agent_detail" : "hub.bar.agent_none")
            Segmented {
                options: [{ value: "generic", label: I18n.t("hub.bar.agent_generic") }, { value: "brand", label: I18n.t("hub.bar.agent_brand") }]
                current: Theme.agentLogo ? "brand" : "generic"
                onChosen: v => page.setNow("bar.agentIcon", v)
            }
        }
    }

    Button {
        visible: page.part === "theme"
        text: I18n.t("hub.reset"); danger: true
        Layout.alignment: Qt.AlignRight
        onClicked: System.run(System.script("wabi-theme") + " reset")
    }
}
