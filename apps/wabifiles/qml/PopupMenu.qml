import QtQuick
import QtQuick.Layouts
import Wabi

// the right-click menu: an island where the click was (kept inside the window), its entries with their icon and, on
// the right, their key drawn as a key. ↑ ↓ choose · Enter does it · Esc (or a click outside) closes.
// entries: [{icon, text, keys, run, enabled, line}] (line: true = a line between groups)
Item {
    id: pm
    anchors.fill: parent
    visible: false
    property var entries: []
    property int current: -1
    signal closed()
    // where it was asked to open; the box keeps itself inside the window with its real size (a binding: the size is
    // known only once the new entries are drawn)
    property real wantX: 0
    property real wantY: 0
    function show(x, y, list) {
        entries = list;
        current = entries.findIndex(e => !e.line && e.enabled !== false);
        wantX = x; wantY = y;
        visible = true;
        box.opacity = 0; box.rise = -Theme.gapMedium;
        Qt.callLater(() => { box.opacity = 1; box.rise = 0 });
        keys.forceActiveFocus();
    }
    function hide() { if (visible) { visible = false; closed() } }
    function step(d) {
        let i = current;
        for (let n = 0; n < entries.length; n++) {
            i = (i + d + entries.length) % entries.length;
            if (!entries[i].line && entries[i].enabled !== false) { current = i; return }
        }
    }
    function run(i) {
        const e = entries[i];
        if (!e || e.line || e.enabled === false) return;
        hide();
        e.run();
    }

    MouseArea { anchors.fill: parent; acceptedButtons: Qt.AllButtons; onPressed: pm.hide() }
    Item {
        id: keys
        Keys.onPressed: ev => {
            if (ev.key === Qt.Key_Up) pm.step(-1);
            else if (ev.key === Qt.Key_Down) pm.step(1);
            else if (ev.key === Qt.Key_Return || ev.key === Qt.Key_Enter) pm.run(pm.current);
            else if (ev.key === Qt.Key_Escape || ev.key === Qt.Key_Left) pm.hide();
            else return;
            ev.accepted = true;
        }
    }

    Rectangle {
        id: box
        x: Math.max(Theme.gapLarge, Math.min(pm.wantX, pm.width - width - Theme.gapLarge))
        // below the click if it fits; if not, above it; never out of the window
        y: Math.max(Theme.gapLarge, pm.wantY + height + Theme.gapLarge <= pm.height ? pm.wantY : Math.min(pm.wantY - height, pm.height - height - Theme.gapLarge))
        property real rise: 0
        transform: Translate { y: box.rise }
        width: Math.max(Theme.sealSize * 7, col.implicitWidth + Theme.gapMedium * 2)
        implicitHeight: col.implicitHeight + Theme.gapMedium * 2
        height: implicitHeight
        radius: Theme.radiusCard
        color: Qt.alpha(Theme.c.surface, 0.98)
        border.width: Theme.borderWidth; border.color: Theme.lineIsland
        Behavior on opacity { NumberAnimation { duration: Theme.timeSwitch } }
        Behavior on rise { NumberAnimation { duration: Theme.timeSwitch; easing.type: Theme.easing } }
        MouseArea { anchors.fill: parent }
        ColumnLayout {
            id: col
            anchors { left: parent.left; right: parent.right; top: parent.top; margins: Theme.gapMedium }
            spacing: 0
            Repeater {
                model: pm.entries
                Item {
                    id: entry
                    required property var modelData
                    required property int index
                    readonly property bool on: pm.current === index
                    readonly property bool usable: modelData.enabled !== false
                    Layout.fillWidth: true
                    implicitWidth: row.implicitWidth + Theme.controlMarginSmall * 2
                    implicitHeight: modelData.line ? Theme.gapMedium * 2 + 1 : Theme.controlHeight
                    Rectangle {
                        visible: entry.modelData.line === true
                        anchors { left: parent.left; right: parent.right; verticalCenter: parent.verticalCenter; margins: Theme.gapSmall }
                        height: 1; color: Theme.lineIsland
                    }
                    Rectangle {
                        visible: !entry.modelData.line
                        anchors.fill: parent; radius: Theme.radiusControl
                        color: entry.on ? Theme.fillSelected : "transparent"
                        Behavior on color { ColorAnimation { duration: Theme.timeSwitch } }
                    }
                    RowLayout {
                        id: row
                        visible: !entry.modelData.line
                        anchors { fill: parent; leftMargin: Theme.controlMarginSmall; rightMargin: Theme.controlMarginSmall }
                        spacing: Theme.gapMedium
                        Label {
                            text: entry.modelData.icon || ""
                            font.family: Theme.iconFont; font.pixelSize: Theme.iconSize
                            color: entry.on ? Theme.c.primary : Theme.c.text_dim
                            opacity: entry.usable ? 1 : 0.4
                            Layout.preferredWidth: Theme.iconSize + Theme.gapSmall
                        }
                        Label {
                            Layout.fillWidth: true
                            text: entry.modelData.text || ""
                            color: entry.on ? Theme.c.primary : Theme.c.text
                            opacity: entry.usable ? 1 : 0.4
                        }
                        Row {
                            spacing: Theme.gapTiny
                            visible: (entry.modelData.keys || []).length > 0
                            Repeater { model: entry.modelData.keys || []; Keycap { required property string modelData; text: modelData } }
                        }
                    }
                    Smile { visible: entry.on && !entry.modelData.line; radius: Theme.radiusControl }
                    MouseArea {
                        anchors.fill: parent; hoverEnabled: true
                        enabled: !entry.modelData.line
                        cursorShape: entry.usable ? Qt.PointingHandCursor : Qt.ArrowCursor
                        onEntered: if (entry.usable) pm.current = entry.index
                        onClicked: pm.run(entry.index)
                    }
                }
            }
        }
    }
}
