import QtQuick
import QtQuick.Layouts
import Wabi
import "kinds.js" as Kinds

// the details of a file or folder: its icon and name, and what it is, how big (a folder's size is counted apart, it
// says "calculando…" meanwhile), what it holds, when it changed, its permissions, owner and path. Esc or a click closes.
Item {
    id: pc
    anchors.fill: parent
    visible: false
    property var item: null
    property var info: ({})
    property string folderSize: ""           // filled when the count ends (main.qml)
    property var tr: (k, a) => k              // the texts and the dates (main.qml gives its own)
    property var dateText: s => ""
    signal closed()
    function show(it, info) { item = it; pc.info = info; folderSize = ""; visible = true; keys.forceActiveFocus() }
    function hide() { if (visible) { visible = false; closed() } }

    Item { id: keys; Keys.onPressed: e => { if (e.key === Qt.Key_Escape || e.key === Qt.Key_Return) { pc.hide(); e.accepted = true } } }
    Rectangle { anchors.fill: parent; color: Qt.alpha("black", 0.35); MouseArea { anchors.fill: parent; onPressed: pc.hide() } }
    Rectangle {
        anchors.centerIn: parent
        width: Theme.sealSize * 12
        height: col.implicitHeight + Theme.panelPadding * 2
        radius: Theme.radiusPanel
        color: Qt.alpha(Theme.c.surface, 0.98)
        border.width: Theme.borderWidth; border.color: Theme.lineIsland
        MouseArea { anchors.fill: parent }
        ColumnLayout {
            id: col
            anchors { left: parent.left; right: parent.right; top: parent.top; margins: Theme.panelPadding }
            spacing: Theme.gapLarge
            RowLayout {
                spacing: Theme.gapLarge
                Rectangle {
                    implicitWidth: Theme.sealSize; implicitHeight: Theme.sealSize
                    radius: Theme.radiusControl; color: Qt.alpha(Theme.c.primary, 0.22)
                    Centered { box: parent; text: pc.item ? Kinds.iconOf(pc.item) : ""; font.family: Theme.iconFont
                               font.pixelSize: Theme.iconSizeBig * 1.5; color: Theme.c.primary }
                }
                ColumnLayout {
                    spacing: 0
                    Layout.fillWidth: true
                    Label { Layout.fillWidth: true; text: pc.item ? pc.item.name : ""; strong: true; font.pixelSize: Theme.fontSub; elide: Text.ElideMiddle }
                    Note { text: pc.tr("files.props.title") }
                }
            }
            Repeater {
                model: pc.item ? [
                    ["kind", pc.info.mime || ""],
                    ["size", pc.info.dir ? (pc.folderSize || pc.tr("files.props.calculating")) : Kinds.size(pc.info.size || 0)],
                    ["items", pc.info.dir ? pc.tr("files.items", pc.info.items) : ""],
                    ["modified", pc.dateText(pc.info.mtime)],
                    ["mode", pc.info.mode || ""],
                    ["owner", pc.info.owner || ""],
                    ["link", pc.info.link || ""],
                    ["path", pc.item.path]
                ].filter(x => x[1] !== "") : []
                RowLayout {
                    required property var modelData
                    Layout.fillWidth: true
                    spacing: Theme.gapLarge
                    Note { Layout.preferredWidth: Theme.sealSize * 2.5; text: pc.tr("files.props." + modelData[0]) }
                    Label { Layout.fillWidth: true; text: modelData[1]; wrapMode: Text.WrapAnywhere }
                }
            }
            Button { Layout.alignment: Qt.AlignRight; text: pc.tr("files.props.close"); onClicked: pc.hide() }
        }
    }
}
