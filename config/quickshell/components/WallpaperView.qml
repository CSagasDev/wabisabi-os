import QtQuick
import QtQuick.Effects
import QtQuick.Layouts
import Wabi
import Quickshell
import Quickshell.Io
import qs.services

// the wallpapers, as a carousel: the chosen card at full size with its name and the smile, the others smaller and dimmer;
// on top, the collections (the folders). It lives inside the menu (Menu ▸ Wallpapers, Super+W, the Hub): the menu's island
// stretches into it. ← → (or the wheel) move · Enter or a click on the chosen one puts it (and repaints everything with
// its colors) · Tab changes collection · Esc goes back. It stays after choosing, so you can try several.
// The list and the thumbnails come from scripts/wabi-wallpapers-list (thumbnails made once, 512 px).
ColumnLayout {
    id: win
    signal escaped()
    property bool closes: false              // Esc closes (opened straight, not from the menu): its key says so
    function focusIt() { carousel.forceActiveFocus() }
    spacing: Theme.gapLarge

    property var all: []                 // every wallpaper: { path, name, collection, thumb, current }
    property bool loading: true
    property string collection: ""       // "" = all
    readonly property var collections: [...new Set(all.map(w => w.collection))]
    readonly property var shown: collection === "" ? all : all.filter(w => w.collection === collection)
    property string applied: ""          // the one just put (until the list is read again)

    Process {
        running: true
        command: [System.script("wabi-wallpapers-list")]
        stdout: StdioCollector {
            onStreamFinished: {
                try { win.all = JSON.parse(text) } catch (e) { win.all = [] }
                win.loading = false;
                const i = win.all.findIndex(w => w.current);
                carousel.currentIndex = Math.max(0, i);
                carousel.positionViewAtIndex(carousel.currentIndex, ListView.Center);
            }
        }
    }
    function apply(w) {
        if (!w) return;
        applied = w.path;
        System.run(System.script("wabi-wallpaper") + " '" + w.path.replace(/'/g, "'\\''") + "'");
    }
    function isCurrent(w) { return applied !== "" ? w.path === applied : w.current }
    function nextCollection() {
        const list = [""].concat(collections);
        collection = list[(list.indexOf(collection) + 1) % list.length];
        carousel.currentIndex = 0;
    }

    RowLayout {
        Layout.fillWidth: true
        spacing: Theme.gapLarge
        Item { Layout.fillWidth: true }
        Segmented {
            options: [{ value: "", label: I18n.t("wallpapers.all") }].concat(win.collections.map(c => ({ value: c, label: c })))
            current: win.collection
            onChosen: v => { win.collection = v; carousel.currentIndex = 0 }
        }
    }

    ListView {
        id: carousel
        Layout.fillWidth: true
        Layout.preferredHeight: Theme.wallCardHeight + Theme.gapLarge
        orientation: ListView.Horizontal
        model: win.shown
        spacing: Theme.wallSpacing
        clip: true
        focus: true
        highlightRangeMode: ListView.StrictlyEnforceRange
        preferredHighlightBegin: (width - Theme.wallCardWidth) / 2
        preferredHighlightEnd: (width + Theme.wallCardWidth) / 2
        highlightMoveDuration: Theme.timeFade
        Keys.onReturnPressed: win.apply(win.shown[currentIndex])
        Keys.onEnterPressed: win.apply(win.shown[currentIndex])
        Keys.onEscapePressed: win.escaped()
        Keys.onTabPressed: win.nextCollection()

        delegate: Item {
            id: card
            required property var modelData
            required property int index
            readonly property bool chosen: ListView.isCurrentItem
            width: Theme.wallCardWidth; height: Theme.wallCardHeight
            scale: chosen ? 1 : Theme.wallSideScale
            opacity: chosen ? 1 : Theme.wallSideOpacity
            Behavior on scale { NumberAnimation { duration: Theme.timeFade; easing.type: Theme.easing } }
            Behavior on opacity { NumberAnimation { duration: Theme.timeFade; easing.type: Theme.easing } }

            Image {
                id: thumb
                anchors.fill: parent
                source: "file://" + card.modelData.thumb
                fillMode: Image.PreserveAspectCrop
                asynchronous: true; smooth: true; mipmap: true
                visible: false
            }
            Rectangle { id: roundMask; anchors.fill: parent; radius: Theme.radiusCard; visible: false; layer.enabled: true }
            MultiEffect {
                anchors.fill: parent
                source: thumb
                maskEnabled: true; maskSource: roundMask
                maskThresholdMin: 0.5; maskSpreadAtMin: 1.0
            }
            Rectangle {          // border: the primary on the chosen one
                anchors.fill: parent; radius: Theme.radiusCard; color: "transparent"
                border.width: card.chosen ? Theme.ringWidth : Theme.borderWidth
                border.color: card.chosen ? Theme.c.primary : Theme.lineIsland
            }
            Rectangle {          // "in use" mark
                visible: win.isCurrent(card.modelData)
                anchors { top: parent.top; right: parent.right; margins: Theme.gapMedium }
                width: inUse.implicitWidth + Theme.controlMarginSmall * 2; height: Theme.controlHeightSmall
                radius: height / 2; color: Theme.c.primary
                Label { id: inUse; anchors.centerIn: parent; text: I18n.t("wallpapers.in_use"); color: Theme.c.on_primary; font.pixelSize: Theme.fontNote; strong: true }
            }
            MouseArea {
                anchors.fill: parent; cursorShape: Qt.PointingHandCursor
                onClicked: card.chosen ? win.apply(card.modelData) : carousel.currentIndex = card.index
            }
        }
        WheelHandler { onWheel: e => carousel.currentIndex = Math.max(0, Math.min(carousel.count - 1, carousel.currentIndex + (e.angleDelta.y < 0 || e.angleDelta.x < 0 ? 1 : -1))) }
    }

    // the chosen one: its name, the smile under it, and its collection
    ColumnLayout {
        Layout.alignment: Qt.AlignHCenter
        spacing: 0
        Label {
            Layout.alignment: Qt.AlignHCenter
            text: win.loading ? I18n.t("wallpapers.loading") : (win.shown.length ? win.shown[carousel.currentIndex].name : I18n.t("wallpapers.empty"))
            strong: true; font.pixelSize: Theme.fontSub
        }
        Item {          // the smile fills its parent, so it goes in its own box (a layout must not anchor it)
            visible: !win.loading && win.shown.length > 0
            Layout.alignment: Qt.AlignHCenter
            Layout.preferredWidth: Theme.wallCardWidth / 3; Layout.preferredHeight: Theme.gapMedium
            Smile { radius: Theme.gapMedium }
        }
        Note {
            Layout.alignment: Qt.AlignHCenter
            text: !win.loading && win.shown.length ? win.shown[carousel.currentIndex].collection : ""
        }
    }
    Row {            // the keys, drawn as keys
        Layout.alignment: Qt.AlignHCenter
        spacing: Theme.gapSmall
        Keycap { text: "←" } Keycap { text: "→" }
        Note { anchors.verticalCenter: parent.verticalCenter; text: I18n.t("launcher.key_choose") + "   " }
        Keycap { text: "Enter" }
        Note { anchors.verticalCenter: parent.verticalCenter; text: I18n.t("wallpapers.key_set") + "   " }
        Keycap { text: "Tab" }
        Note { anchors.verticalCenter: parent.verticalCenter; text: I18n.t("wallpapers.key_collection") + "   " }
        Keycap { text: "Esc" }
        Note { anchors.verticalCenter: parent.verticalCenter; text: I18n.t(win.closes ? "launcher.key_close" : "launcher.key_back") }
    }
}
