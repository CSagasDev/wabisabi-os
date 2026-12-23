// Wabi View · the image viewer of Wabi, with the desktop's flavor (module Wabi: theme, pieces, the smile).
// On top: the seal, the picture's name and its details, and its buttons (edit, copy, open the folder, the trash).
// In the middle the picture, fitted; the wheel zooms where the mouse is, dragging moves it, a double click goes between
// fitted and its real size. ‹ › on the sides and, at the bottom, a strip with the other pictures of the folder.
// Keys: ← → another · + − zoom · 0 fit · 1 real size · F full screen · E edit (R: edit, turned) · Ctrl+C copy ·
// Supr to the trash · Esc leaves full screen, then closes.
// wabiview [FILE or FOLDER] · --screenshot FILE.png (with QT_QPA_PLATFORM=offscreen): draws it, saves it and quits.
import QtQuick
import QtQuick.Layouts
import QtQuick.Window
import QtCore
import Wabi
import wabi.view

Window {
    id: win
    width: 1200; height: 800
    visible: true
    title: current ? current.name : t("view.title")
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
    readonly property var locale: Qt.locale(strings["files.locale"] || "es_MX")

    // ---- the pictures of the folder ----
    Images { id: images }
    property var files: []
    property int index: 0
    readonly property var current: files[index] || null
    property int reload: 0                    // after saving over it: read the file again
    function openPath(p) {
        const r = JSON.parse(images.open(p));
        files = r.files.sort((a, b) => a.name.localeCompare(b.name, undefined, { numeric: true, sensitivity: "base" }));
        index = Math.max(0, files.findIndex(f => f.path === r.start));
        fitView();
    }
    function go(d) { if (files.length) { index = (index + d + files.length) % files.length; fitView() } }
    Component.onCompleted: {
        loadTheme();
        const args = Qt.application.arguments.slice(1);
        const shot = args.indexOf("--screenshot");
        const given = args.find((a, i) => !a.startsWith("--") && (shot < 0 || i !== shot + 1));
        openPath(given || images.pictures());
        if (args.indexOf("--edit") >= 0 && current) editor.open(current.path);
        if (args.indexOf("--keys") >= 0) keySheet.shown = true;      // for tests: the keys open
        // test: --test-edit draws a line and a frame, crops, turns and saves a copy, then quits
        if (args.indexOf("--test-edit") >= 0 && current) {
            editor.open(current.path);
            editor.addMark({ type: "pen", color: "#ff0000", width: 12, pts: [{ x: 50, y: 50 }, { x: 400, y: 300 }] });
            editor.addMark({ type: "rect", color: "#00ff00", width: 10, x: 100, y: 100, w: 300, h: 200 });
            editor.addMark({ type: "pixel", color: "#000", width: 4, x: 500, y: 100, w: 300, h: 300 });
            if (args.indexOf("--test-plain") < 0) { editor.crop = [0, 0, 1000, 600]; editor.rotate = 90 }
            editor.saved.connect(p => { console.log("TEST saved " + p); Qt.quit() });
            Qt.callLater(() => editor.save(false));
        }
    }

    // ---- zoom: 0 = fitted; otherwise its scale (1 = real size) ----
    property real zoom: 0
    property real panX: 0
    property real panY: 0
    readonly property real fitScale: pic.implicitWidth > 0 ? Math.min(view.width / pic.implicitWidth, view.height / pic.implicitHeight, 1) : 1
    readonly property real shownScale: zoom > 0 ? zoom : fitScale
    function fitView() { zoom = 0; panX = 0; panY = 0 }
    function zoomAt(f, px, py) {
        const old = shownScale, next = Math.max(fitScale * 0.5, Math.min(old * f, 16));
        // keep the point under the mouse where it was
        const cx = px - view.width / 2 - panX, cy = py - view.height / 2 - panY;
        panX -= cx * (next / old - 1); panY -= cy * (next / old - 1);
        zoom = next;
    }

    function trash() {
        if (!current) return;
        const e = images.trash(current.path);
        if (e) { notice(t("view.err.trash") + ": " + e); return }
        notice(t("view.done.trash", current.name));
        const f = files.slice(); f.splice(index, 1); files = f;
        index = Math.min(index, files.length - 1);
        fitView();
    }
    function copy() { if (current) { images.copyImage(current.path); notice(t("view.done.copied")) } }
    function edit(turned) { if (current) { editor.open(current.path); if (turned) editor.rotate = 90 } }
    function size(b) { return b < 1e6 ? Math.round(b / 1e3) + " KB" : (b / 1e6).toFixed(1) + " MB" }

    property string message: ""
    function notice(m) { message = m; noticeTimer.restart() }
    Timer { id: noticeTimer; interval: 3500; onTriggered: win.message = "" }

    Item {
        id: viewer
        anchors.fill: parent
        visible: !editor.visible
        focus: !editor.visible
        Keys.onPressed: e => {
            const ctrl = e.modifiers & Qt.ControlModifier;
            if (e.key === Qt.Key_Left || e.key === Qt.Key_PageUp) win.go(-1);
            else if (e.key === Qt.Key_Right || e.key === Qt.Key_PageDown || e.key === Qt.Key_Space) win.go(1);
            else if (e.key === Qt.Key_Plus || e.key === Qt.Key_Equal) win.zoomAt(1.25, view.width / 2, view.height / 2);
            else if (e.key === Qt.Key_Minus) win.zoomAt(0.8, view.width / 2, view.height / 2);
            else if (e.key === Qt.Key_0) win.fitView();
            else if (e.key === Qt.Key_1) { win.fitView(); win.zoom = 1 }
            else if (e.key === Qt.Key_F || e.key === Qt.Key_F11) win.visibility = win.visibility === Window.FullScreen ? Window.Windowed : Window.FullScreen;
            else if (e.key === Qt.Key_E) win.edit(false);
            else if (e.key === Qt.Key_R) win.edit(true);
            else if (ctrl && e.key === Qt.Key_C) win.copy();
            else if (e.key === Qt.Key_Delete) win.trash();
            else if (e.key === Qt.Key_F1) keySheet.toggle();
            else if (e.key === Qt.Key_Home) { win.index = 0; win.fitView() }
            else if (e.key === Qt.Key_End) { win.index = win.files.length - 1; win.fitView() }
            else if (e.key === Qt.Key_Escape) { if (win.visibility === Window.FullScreen) win.visibility = Window.Windowed; else Qt.quit() }
            else return;
            e.accepted = true;
        }
        readonly property bool full: win.visibility === Window.FullScreen

        ColumnLayout {
            anchors { fill: parent; margins: viewer.full ? 0 : Theme.panelPadding }
            spacing: Theme.gapLarge

            // ---- the name, its details, its buttons ----
            RowLayout {
                visible: !viewer.full
                Layout.fillWidth: true
                spacing: Theme.gapLarge
                Seal {}
                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: 0
                    Label { Layout.fillWidth: true; text: win.current ? win.current.name : win.t("view.title"); strong: true; font.pixelSize: Theme.fontTitle; elide: Text.ElideMiddle }
                    Note {
                        text: !win.current ? "" : [pic.implicitWidth > 0 ? pic.implicitWidth + " × " + pic.implicitHeight : "", win.size(win.current.size),
                               new Date(win.current.mtime * 1000).toLocaleDateString(win.locale, "d MMM yyyy").replace(".", ""),
                               (win.index + 1) + " / " + win.files.length].filter(x => x).join("  ·  ")
                    }
                }
                Bubble { text: "󰆏"; inPanel: true; onClicked: win.copy() }
                Bubble { text: "󰩺"; inPanel: true; onClicked: win.trash() }
                Button { icon: ""; text: "󰏫  " + win.t("view.edit"); active: true; onClicked: win.edit(false) }
            }

            // ---- the picture, and the keys' panel when it is open ----
            RowLayout {
                Layout.fillWidth: true; Layout.fillHeight: true
                spacing: Theme.gapLarge
                Item {
                    id: view
                    Layout.fillWidth: true; Layout.fillHeight: true
                    clip: true
                    Image {
                        id: pic
                        readonly property bool gif: win.current ? /\.gif$/i.test(win.current.name) : false
                        source: win.current ? "file://" + win.current.path + "?" + win.reload : ""
                        cache: false; asynchronous: true; smooth: win.shownScale < 2; mipmap: true
                        width: implicitWidth * win.shownScale; height: implicitHeight * win.shownScale
                        x: (view.width - width) / 2 + win.panX; y: (view.height - height) / 2 + win.panY
                        opacity: status === Image.Ready && !gif ? 1 : 0
                        Behavior on opacity { NumberAnimation { duration: Theme.timeSwitch } }
                    }
                    AnimatedImage {      // a GIF moves (the picture above only gives its size)
                        visible: pic.gif
                        x: pic.x; y: pic.y; width: pic.width; height: pic.height
                        source: pic.gif ? pic.source : ""
                        playing: pic.gif; cache: false
                    }
                    Note { anchors.centerIn: parent; visible: win.files.length === 0; text: win.t("view.empty") }
                    WheelHandler {
                        onWheel: ev => win.zoomAt(ev.angleDelta.y > 0 ? 1.15 : 1 / 1.15, ev.x, ev.y)
                    }
                    DragHandler {
                        target: null
                        property real startX: 0
                        property real startY: 0
                        onActiveChanged: if (active) { startX = win.panX; startY = win.panY }
                        onTranslationChanged: if (active) { win.panX = startX + translation.x; win.panY = startY + translation.y }
                    }
                    TapHandler {
                        onDoubleTapped: ev => { if (win.zoom > 0) win.fitView(); else win.zoomAt(1 / win.shownScale, ev.position.x, ev.position.y) }
                    }
                    // ‹ › on the sides
                    Bubble { anchors { left: parent.left; verticalCenter: parent.verticalCenter; leftMargin: Theme.gapLarge }
                             visible: win.files.length > 1; text: "󰅁"; inPanel: true; onClicked: win.go(-1) }
                    Bubble { anchors { right: parent.right; verticalCenter: parent.verticalCenter; rightMargin: Theme.gapLarge }
                             visible: win.files.length > 1; text: "󰅂"; inPanel: true; onClicked: win.go(1) }
                    // the zoom, while it is not fitted
                    Rectangle {
                        visible: win.zoom > 0
                        anchors { right: parent.right; bottom: parent.bottom; margins: Theme.gapLarge }
                        width: zl.implicitWidth + Theme.controlMargin * 2; height: Theme.controlHeight * 0.8
                        radius: height / 2; color: Qt.alpha(Theme.c.surface, 0.85); border.width: Theme.borderWidth; border.color: Theme.lineIsland
                        Label { id: zl; anchors.centerIn: parent; text: Math.round(win.shownScale * 100) + " %" }
                    }
                }
                KeySheet {
                    id: keySheet
                    title: win.t("keys.title")
                    groups: [
                        { title: win.t("keys.group.view"), keys: [
                            { keys: ["←", "→"], text: win.t("view.key_other") }, { keys: [win.t("keys.wheel")], text: win.t("keys.zoom") },
                            { keys: ["+", "−"], text: win.t("keys.zoom") }, { keys: ["0"], text: win.t("view.key_fit") },
                            { keys: ["1"], text: win.t("keys.real_size") }, { keys: ["F"], text: win.t("view.key_full") } ] },
                        { title: win.t("keys.group.picture"), keys: [
                            { keys: ["E"], text: win.t("view.key_edit") }, { keys: ["R"], text: win.t("keys.edit_turned") },
                            { keys: ["Ctrl", "C"], text: win.t("view.key_copy") }, { keys: [win.t("files.key.del")], text: win.t("view.key_trash") } ] }
                    ]
                }
            }

            // ---- the other pictures of the folder ----
            ListView {
                id: strip
                visible: !viewer.full && win.files.length > 1
                Layout.fillWidth: true
                Layout.preferredHeight: Theme.sealSize * 1.8
                orientation: ListView.Horizontal
                spacing: Theme.gapSmall
                clip: true
                model: win.files
                currentIndex: win.index
                highlightRangeMode: ListView.ApplyRange
                preferredHighlightBegin: width / 2 - height * 0.8
                preferredHighlightEnd: width / 2 + height * 0.8
                highlightMoveDuration: Theme.timeFade
                delegate: Item {
                    required property var modelData
                    required property int index
                    readonly property bool on: index === win.index
                    width: height * 1.5; height: ListView.view.height
                    Rectangle {
                        anchors.fill: parent; radius: Theme.radiusControl
                        color: Qt.alpha(Theme.c.text, 0.05)
                        border.width: parent.on ? Theme.ringWidth + 1 : 0; border.color: Theme.c.primary
                    }
                    Image {
                        anchors { fill: parent; margins: Theme.gapSmall }
                        source: "file://" + modelData.path
                        sourceSize: Qt.size(width * 2, height * 2)
                        fillMode: Image.PreserveAspectCrop; asynchronous: true; cache: true
                        opacity: parent.on || thumbArea.containsMouse ? 1 : 0.55
                        Behavior on opacity { NumberAnimation { duration: Theme.timeSwitch } }
                    }
                    MouseArea { id: thumbArea; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                                onClicked: { win.index = index; win.fitView() } }
                }
            }

            // ---- what happened, and the keys ----
            RowLayout {
                visible: !viewer.full
                Layout.fillWidth: true
                spacing: Theme.gapLarge
                Label {
                    Layout.fillWidth: true
                    text: win.message; color: Theme.c.primary; elide: Text.ElideRight
                    opacity: win.message !== "" ? 1 : 0
                    Behavior on opacity { NumberAnimation { duration: Theme.timeFade } }
                }
                Bubble { text: "󰌌"; inPanel: true; active: keySheet.shown; onClicked: keySheet.toggle() }
            }
        }
    }

    Editor {
        id: editor
        anchors.fill: parent
        visible: false
        images: images
        tr: win.t
        onClosed: viewer.forceActiveFocus()
        onNotice: m => win.notice(m)
        onKeysAsked: keySheet.toggle()
        keysShown: keySheet.shown
        keyGroups: [
            { title: win.t("keys.group.editor"), keys: [
                { keys: ["Ctrl", "Z"], text: win.t("view.key_undo") }, { keys: ["Ctrl", "C"], text: win.t("view.key_copy") },
                { keys: ["Ctrl", "S"], text: win.t("view.key_save_copy") }, { keys: ["Esc"], text: win.t("view.cancel") },
                { keys: ["F1"], text: win.t("keys.toggle") } ] }
        ]
        onSaved: p => {
            // a copy: it joins the strip and is shown; over the original: read again
            if (p === win.current.path) win.reload++;
            else { win.openPath(p) }
        }
    }


    // what is remembered for the next time: whether the keys' panel was open
    Settings {
        location: StandardPaths.writableLocation(StandardPaths.GenericStateLocation) + "/wabi/apps.ini"
        category: "wabiview"
        property alias keys: keySheet.shown
    }

    // test hook: --screenshot FILE.png
    Timer {
        interval: 1200
        running: Qt.application.arguments.indexOf("--screenshot") >= 0
        onTriggered: {
            const file = Qt.application.arguments[Qt.application.arguments.indexOf("--screenshot") + 1];
            win.contentItem.grabToImage(r => { r.saveToFile(file); Qt.quit() });
        }
    }
}
