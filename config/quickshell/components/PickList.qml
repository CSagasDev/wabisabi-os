import QtQuick
import Wabi

// the list of "simple with flavor" (the menu, the launcher, the Hub's pages): rows without a box (LauncherRow) and a
// highlight that slides under the chosen one, with the primary bar on its left and a smile that draws itself.
// rows: [{ icon, image, text, detail, trailing, separator, title }] · ↑ ↓ through step(), which jumps the separators.
//   capped: no taller than maxRows rows (the menu); otherwise it takes the height it is given (the Hub's sidebar)
//   cascading: the rows arrive one after the other (when a list opens) · shift: a slide of the whole list (submenus)
Item {
    id: pl
    property var rows: []
    property string match: ""
    property bool cascading: false
    property bool capped: true
    property int maxRows: Theme.launcherRows
    property real shift: 0
    property bool followMouse: true      // false: the highlight stays on the chosen row (the Hub's open page)
    property alias currentIndex: list.currentIndex
    readonly property alias currentItem: list.currentItem
    readonly property alias count: list.count
    signal activated(int index)
    implicitHeight: capped ? Math.min(list.contentHeight, maxRows * Theme.launcherRowHeight) : list.contentHeight

    function first() { let i = 0; while (i < rows.length && rows[i].separator) i++; return i }
    function step(d) {
        let i = list.currentIndex;
        do { i += d } while (i >= 0 && i < rows.length && rows[i].separator);
        if (i >= 0 && i < rows.length) { list.currentIndex = i; list.positionViewAtIndex(i, ListView.Contain) }
    }
    function pulse() { if (list.currentItem) list.currentItem.pulse() }
    onRowsChanged: list.currentIndex = first()

    ListView {
        id: list
        x: pl.shift; width: parent.width; height: parent.height
        model: pl.rows
        spacing: Theme.gapTiny
        clip: true
        boundsBehavior: Flickable.StopAtBounds
        highlightMoveDuration: Theme.timeSwitch
        highlightResizeDuration: 0
        highlight: Item {
            id: hl
            property real drawn: 1
            Rectangle { anchors.fill: parent; radius: Theme.radiusControl; color: Theme.fillSelected }
            Rectangle {          // the bar of the chosen one
                anchors { left: parent.left; verticalCenter: parent.verticalCenter }
                width: Theme.ringWidth + 1; height: parent.height - Theme.gapLarge * 2
                radius: width / 2; color: Theme.c.primary
            }
            Item {               // the smile draws itself from left to right
                anchors { left: parent.left; top: parent.top; bottom: parent.bottom }
                width: parent.width * hl.drawn; clip: true
                Smile { width: hl.width; height: hl.height; radius: Theme.radiusControl }
            }
            NumberAnimation { id: draw; target: hl; property: "drawn"; from: 0; to: 1; duration: Theme.timeFade; easing.type: Theme.easing }
            Connections { target: list; function onCurrentIndexChanged() { draw.restart() } }
        }
        delegate: LauncherRow {
            required property var modelData
            required property int index
            width: ListView.view.width
            separator: !!modelData.separator; title: modelData.title || ""
            icon: modelData.icon || ""; image: modelData.image || ""
            text: modelData.text || ""; detail: modelData.detail || ""; trailing: modelData.trailing || ""
            match: pl.match
            current: ListView.isCurrentItem
            cascade: pl.cascading ? Math.min(index, pl.maxRows) * Theme.timeFade / 8 : -1
            onHovered: if (pl.followMouse) list.currentIndex = index
            onClicked: { list.currentIndex = index; pl.activated(index) }
        }
    }
}
