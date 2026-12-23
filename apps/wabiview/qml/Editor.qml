import QtQuick
import QtQuick.Layouts
import Wabi

// the editor: the picture fitted in the middle and, on top, the tools. Crop (free · 1:1 · 16:9 · 4:3), turn, mirror;
// pen, arrow, frame, text, pixelate (to hide data) and highlighter, in the theme's colors and three widths; undo.
// Everything is drawn on the picture in its own pixels; saving grabs it at full size and the crop, turn and mirror are
// applied then (Images.store, with magick). Copy · Save a copy (the original stays) · Save (over the original).
// Keys: Ctrl+Z undo · Ctrl+C copy · Ctrl+S save a copy · Esc cancels the text, then the crop, then the editor.
Item {
    id: ed
    property string source: ""
    property var images: null
    property var tr: (k, ...a) => k
    signal closed()
    signal saved(string path)
    signal notice(string text)
    signal keysAsked()
    property bool keysShown: false           // the viewer remembers it; ⌨ and F1 ask the viewer
    property var keyGroups: []

    property string tool: "pen"
    property color ink: Theme.c.primary
    property int widthLevel: 1               // 0 · 1 · 2
    property var marks: []
    property int rotate: 0
    property bool flip: false
    property var crop: null                  // [x, y, w, h] in the picture's pixels
    property string aspect: "free"           // free · 1 · 16/9 · 4/3
    property bool exporting: false
    property var drawing: null               // the mark being drawn
    readonly property real natW: picture.implicitWidth
    readonly property real natH: picture.implicitHeight
    readonly property real baseWidth: Math.max(2, Math.round(Math.max(natW, natH) / 450))
    readonly property real stroke: baseWidth * [1, 2, 3.5][widthLevel]
    readonly property bool canOverwrite: /\.(png|jpe?g|webp|bmp|tiff?)$/i.test(source)

    function open(path) {
        source = path; marks = []; rotate = 0; flip = false; crop = null; tool = "pen"; drawing = null; textBox.visible = false;
        visible = true; keys.forceActiveFocus();
    }
    function close() { visible = false; closed() }
    function undo() { if (marks.length) marks = marks.slice(0, -1); else if (crop) crop = null }
    function addMark(m) { marks = marks.concat([m]) }

    // ---- saving: the picture with its marks at full size, then crop · mirror · turn ----
    function grab(then) {
        exporting = true; textBox.commit();
        paper.grabToImage(r => {
            const tmp = images.tempFile();
            r.saveToFile(tmp);
            exporting = false;
            then(tmp, JSON.stringify({ crop: crop, rotate: rotate, flip: flip }));
        });
    }
    function copy() {
        grab((tmp, ops) => {
            const out = tmp.replace(/\.png$/, "-out.png");
            const e = images.store(tmp, out, ops);
            if (e) notice(tr("view.err.save") + ": " + e); else { images.copyImage(out); notice(tr("view.done.copied")) }
        });
    }
    function save(over) {
        const target = over ? source : images.copyName(source, tr("view.edited"));
        grab((tmp, ops) => {
            const e = images.store(tmp, target, ops);
            if (e) notice(tr("view.err.save") + ": " + e);
            else { notice(tr(over ? "view.done.saved" : "view.done.saved_copy", target.split("/").pop())); saved(target); close() }
        });
    }

    Rectangle { anchors.fill: parent; color: Theme.c.surface }
    Item {
        id: keys
        focus: true
        Keys.onPressed: e => {
            const ctrl = e.modifiers & Qt.ControlModifier;
            if (ctrl && e.key === Qt.Key_Z) ed.undo();
            else if (ctrl && e.key === Qt.Key_C) ed.copy();
            else if (ctrl && e.key === Qt.Key_S) ed.save(false);
            else if (e.key === Qt.Key_Escape) { if (ed.tool === "crop" && ed.crop) ed.crop = null; else ed.close() }
            else if (e.key === Qt.Key_F1) ed.keysAsked();
            else return;
            e.accepted = true;
        }
    }

    ColumnLayout {
        anchors { fill: parent; margins: Theme.panelPadding }
        spacing: Theme.gapLarge

        // ---- the tools ----
        RowLayout {
            Layout.fillWidth: true
            spacing: Theme.gapMedium
            Seal {}
            Label { text: ed.tr("view.edit"); strong: true; font.pixelSize: Theme.fontTitle }
            Item { width: Theme.gapLarge }
            Repeater {
                model: [["crop", "󰆞"], ["pen", "󰏫"], ["arrow", "󰁜"], ["rect", "󰝤"], ["text", "󰊄"], ["pixel", "󰋁"], ["highlight", "󰸱"]]
                Bubble {
                    required property var modelData
                    text: modelData[1]; inPanel: true; active: ed.tool === modelData[0]
                    onClicked: { ed.tool = modelData[0]; keys.forceActiveFocus() }
                }
            }
            Rectangle { width: Theme.borderWidth; height: Theme.bubble; color: Theme.lineIsland }
            Bubble { text: "󰑥"; inPanel: true; onClicked: ed.rotate = (ed.rotate + 90) % 360 }
            Bubble { text: "󰯍"; inPanel: true; active: ed.flip; onClicked: ed.flip = !ed.flip }
            Bubble { text: "󰕌"; inPanel: true; dim: ed.marks.length === 0 && !ed.crop; onClicked: ed.undo() }
            Rectangle { width: Theme.borderWidth; height: Theme.bubble; color: Theme.lineIsland }
            // the colors (the theme's primary first) and the widths
            Repeater {
                model: [Theme.c.primary, Theme.fixedRed, Theme.amber, "#ffffff", "#141414"]
                Rectangle {
                    required property var modelData
                    width: Theme.bubble * 0.7; height: width; radius: width / 2
                    color: modelData
                    border.width: Qt.colorEqual(ed.ink, modelData) ? Theme.ringWidth + 1 : Theme.borderWidth
                    border.color: Qt.colorEqual(ed.ink, modelData) ? Theme.c.text : Theme.lineIsland
                    MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: ed.ink = parent.modelData }
                }
            }
            Repeater {
                model: 3
                Bubble {
                    required property int index
                    text: ["󰝥", "󰝦", "󰪥"][index]; inPanel: true; active: ed.widthLevel === index
                    size: Theme.iconSize * [0.6, 0.85, 1.1][index]
                    onClicked: ed.widthLevel = index
                }
            }
            Item { Layout.fillWidth: true }
            Button { text: ed.tr("view.cancel"); onClicked: ed.close() }
            Button { text: ed.tr("view.copy"); onClicked: ed.copy() }
            Button { text: ed.tr("view.save_copy"); active: true; onClicked: ed.save(false) }
            Button { visible: ed.canOverwrite; text: ed.tr("view.save"); danger: true; onClicked: ed.save(true) }
        }
        // the crop's shapes, while cropping
        RowLayout {
            visible: ed.tool === "crop"
            spacing: Theme.gapMedium
            Note { text: ed.tr("view.crop_hint") }
            Segmented {
                options: [["free", "view.aspect_free"], ["1", "1:1"], ["16/9", "16:9"], ["4/3", "4:3"]].map(o => ({ value: o[0], label: o[1].indexOf(":") > 0 ? o[1] : ed.tr(o[1]) }))
                current: ed.aspect
                onChosen: v => { ed.aspect = v; ed.crop = null }
            }
        }

        // ---- the picture, and the keys' panel when it is open ----
        RowLayout {
            Layout.fillWidth: true; Layout.fillHeight: true
            spacing: Theme.gapLarge
            Item {
                id: stage
                Layout.fillWidth: true; Layout.fillHeight: true
                clip: true
                readonly property bool sideways: ed.rotate % 180 !== 0
                readonly property real fit: ed.natW > 0 ? Math.min(width / (sideways ? ed.natH : ed.natW), height / (sideways ? ed.natW : ed.natH), 2) : 1

                Item {
                    id: turn
                    width: ed.natW * stage.fit; height: ed.natH * stage.fit
                    anchors.centerIn: parent
                    transform: [
                        Scale { origin.x: turn.width / 2; origin.y: turn.height / 2; xScale: ed.flip ? -1 : 1 },
                        Rotation { origin.x: turn.width / 2; origin.y: turn.height / 2; angle: ed.rotate }
                    ]
                    // the picture in its own pixels, shown smaller: what is grabbed when saving
                    Item {
                        id: paper
                        width: ed.natW; height: ed.natH
                        scale: stage.fit; transformOrigin: Item.TopLeft
                        Image {
                            id: picture
                            source: ed.source ? "file://" + ed.source : ""
                            cache: false; asynchronous: false; smooth: true
                        }
                        Repeater {
                            model: ed.marks
                            Mark { required property var modelData; m: modelData; base: picture }
                        }
                        Mark { visible: ed.drawing !== null; m: ed.drawing || ({ type: "" }); base: picture }

                        // the words being typed (text tool): Enter keeps them
                        TextInput {
                            id: textBox
                            visible: false
                            color: ed.ink
                            font.pixelSize: ed.stroke * 7; font.bold: true
                            function commit() {
                                if (visible && text.trim() !== "") ed.addMark({ type: "text", color: String(ed.ink), width: ed.stroke, x: x, y: y, text: text });
                                visible = false; text = "";
                            }
                            onAccepted: { commit(); keys.forceActiveFocus() }
                            Keys.onEscapePressed: { visible = false; text = ""; keys.forceActiveFocus() }
                        }

                        // the crop: the rest dims; while exporting it is not drawn
                        Item {
                            visible: ed.crop !== null && !ed.exporting
                            anchors.fill: parent
                            readonly property var c: ed.crop || [0, 0, 0, 0]
                            Rectangle { x: 0; y: 0; width: parent.width; height: parent.c[1]; color: Qt.rgba(0, 0, 0, 0.55) }
                            Rectangle { x: 0; y: parent.c[1] + parent.c[3]; width: parent.width; height: parent.height - y; color: Qt.rgba(0, 0, 0, 0.55) }
                            Rectangle { x: 0; y: parent.c[1]; width: parent.c[0]; height: parent.c[3]; color: Qt.rgba(0, 0, 0, 0.55) }
                            Rectangle { x: parent.c[0] + parent.c[2]; y: parent.c[1]; width: parent.width - x; height: parent.c[3]; color: Qt.rgba(0, 0, 0, 0.55) }
                            Rectangle {
                                x: parent.c[0]; y: parent.c[1]; width: parent.c[2]; height: parent.c[3]
                                color: "transparent"; border.width: 2 / stage.fit; border.color: Theme.c.primary
                            }
                        }

                        // drawing: press, drag, release (the coordinates are already the picture's pixels)
                        MouseArea {
                            anchors.fill: parent
                            enabled: !ed.exporting
                            cursorShape: ed.tool === "text" ? Qt.IBeamCursor : Qt.CrossCursor
                            property real sx: 0
                            property real sy: 0
                            function box(x, y) {
                                let w = x - sx, h = y - sy;
                                const r = ({ "1": 1, "16/9": 16 / 9, "4/3": 4 / 3 })[ed.aspect];
                                if (ed.tool === "crop" && r) { const side = Math.max(Math.abs(w), Math.abs(h) * r); w = Math.sign(w || 1) * side; h = Math.sign(h || 1) * side / r }
                                const x0 = Math.max(0, Math.min(sx, sx + w)), y0 = Math.max(0, Math.min(sy, sy + h));
                                return [x0, y0, Math.min(Math.abs(w), ed.natW - x0), Math.min(Math.abs(h), ed.natH - y0)];
                            }
                            onPressed: m => {
                                sx = m.x; sy = m.y;
                                const c = String(ed.ink);
                                if (ed.tool === "text") { textBox.commit(); textBox.x = m.x; textBox.y = m.y - textBox.font.pixelSize / 2; textBox.visible = true; textBox.forceActiveFocus(); return }
                                if (ed.tool === "pen" || ed.tool === "highlight") ed.drawing = { type: ed.tool, color: c, width: ed.stroke, pts: [{ x: m.x, y: m.y }] };
                                else if (ed.tool === "arrow") ed.drawing = { type: "arrow", color: c, width: ed.stroke, x1: m.x, y1: m.y, x2: m.x, y2: m.y };
                                else if (ed.tool === "rect" || ed.tool === "pixel") ed.drawing = { type: ed.tool, color: c, width: ed.stroke, x: m.x, y: m.y, w: 0, h: 0 };
                                else if (ed.tool === "crop") ed.crop = [m.x, m.y, 0, 0];
                            }
                            onPositionChanged: m => {
                                const d = ed.drawing;
                                if (ed.tool === "crop" && pressed) { ed.crop = box(m.x, m.y); return }
                                if (!d) return;
                                if (d.type === "pen" || d.type === "highlight") {
                                    const last = d.pts[d.pts.length - 1];
                                    if (Math.hypot(m.x - last.x, m.y - last.y) * stage.fit < 2) return;
                                    ed.drawing = Object.assign({}, d, { pts: d.pts.concat([{ x: m.x, y: m.y }]) });
                                } else if (d.type === "arrow") ed.drawing = Object.assign({}, d, { x2: m.x, y2: m.y });
                                else { const b = box(m.x, m.y); ed.drawing = Object.assign({}, d, { x: b[0], y: b[1], w: b[2], h: b[3] }) }
                            }
                            onReleased: {
                                const d = ed.drawing;
                                if (d && (d.type === "pen" || d.type === "highlight" ? d.pts.length > 1 : d.type === "arrow" ? Math.hypot(d.x2 - d.x1, d.y2 - d.y1) > 4 : d.w > 4 && d.h > 4)) ed.addMark(d);
                                ed.drawing = null;
                                if (ed.tool === "crop" && ed.crop && (ed.crop[2] < 8 || ed.crop[3] < 8)) ed.crop = null;
                            }
                        }
                    }
                }
            }
            KeySheet { shown: ed.keysShown; title: ed.tr("keys.title"); groups: ed.keyGroups }
        }

        // ---- the keys: shown when asked (the viewer's sheet) ----
        Bubble { Layout.alignment: Qt.AlignRight; text: "󰌌"; inPanel: true; onClicked: ed.keysAsked() }

    }
}
