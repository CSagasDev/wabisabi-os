import QtQuick
import QtQuick.Layouts
import Wabi

// a row of the menu and the launcher: no box of its own (the list's highlight slides under the chosen one). The icon in
// a tinted square (or the app's own icon), the name (what matches the search, in the primary) and, under it, what it
// does; "›" when it opens more. A separator row is a small title of the section and a thin line.
//   cascade ≥ 0: it comes in after that many ms (the rows of a list arrive one after the other)
//   pulse(): a short press, when it is opened
Item {
    id: r
    property bool separator: false
    property string title: ""             // the section's name, on a separator
    property string icon: ""
    property string image: ""
    property string text: ""
    property string detail: ""
    property string trailing: ""
    property string match: ""             // what was searched: those letters go in the primary
    property bool current: false
    readonly property bool hot: current || area.containsMouse      // the mouse over it also lights it up
    property int cascade: -1
    signal clicked()
    signal hovered()
    implicitHeight: separator ? (title !== "" ? Theme.launcherRowHeight / 2 + Theme.gapSmall : Theme.gapLarge) : Theme.launcherRowHeight

    function pulse() { press.restart() }
    SequentialAnimation {
        id: press
        NumberAnimation { target: r; property: "scale"; to: 0.97; duration: Theme.timeSwitch / 2; easing.type: Easing.OutQuad }
        NumberAnimation { target: r; property: "scale"; to: 1; duration: Theme.timeSwitch; easing.type: Theme.easing }
    }

    // the name with what matches in the primary (escaped, it is shown as styled text)
    function esc(s) { return s.replace(/&/g, "&amp;").replace(/</g, "&lt;").replace(/>/g, "&gt;") }
    readonly property string shownText: {
        const i = match !== "" ? text.toLowerCase().indexOf(match.toLowerCase()) : -1;
        if (i < 0) return esc(text);
        return esc(text.slice(0, i)) + "<font color='" + Theme.c.primary + "'><b>" + esc(text.slice(i, i + match.length))
             + "</b></font>" + esc(text.slice(i + match.length));
    }

    // coming in, one after the other
    opacity: cascade >= 0 ? 0 : 1
    property real shift: cascade >= 0 ? Theme.gapLarge : 0
    transform: Translate { x: r.shift }
    Component.onCompleted: if (cascade >= 0) arrive.start()
    SequentialAnimation {
        id: arrive
        PauseAnimation { duration: Math.max(0, r.cascade) }
        ParallelAnimation {
            NumberAnimation { target: r; property: "opacity"; to: 1; duration: Theme.timeFade; easing.type: Theme.easing }
            NumberAnimation { target: r; property: "shift"; to: 0; duration: Theme.timeFade; easing.type: Theme.easing }
        }
    }

    // ---- a separator: the section's title and a line ----
    RowLayout {
        visible: r.separator
        anchors { left: parent.left; right: parent.right; bottom: parent.bottom; leftMargin: Theme.controlMargin; rightMargin: Theme.controlMargin; bottomMargin: Theme.gapSmall }
        spacing: Theme.gapMedium
        Note { visible: r.title !== ""; text: r.title.toUpperCase(); font.letterSpacing: 1.5; font.bold: true }
        Rectangle { Layout.fillWidth: true; implicitHeight: Theme.borderWidth; color: Theme.lineIsland }
    }

    // ---- a row ----
    RowLayout {
        visible: !r.separator
        anchors { fill: parent; leftMargin: Theme.controlMargin; rightMargin: Theme.controlMargin }
        spacing: Theme.gapLarge
        Rectangle {
            implicitWidth: Theme.launcherTile; implicitHeight: Theme.launcherTile
            radius: Theme.radiusControl
            color: r.image !== "" ? "transparent" : (r.hot ? Qt.alpha(Theme.c.primary, 0.22) : Qt.alpha(Theme.c.text, 0.06))
            Behavior on color { ColorAnimation { duration: Theme.timeSwitch } }
            Label {
                visible: r.image === ""; anchors.centerIn: parent
                text: r.icon; font.family: Theme.iconFont; font.pixelSize: Theme.iconSizeRow
                color: r.hot ? Theme.c.primary : Theme.c.text_dim
                Behavior on color { ColorAnimation { duration: Theme.timeSwitch } }
            }
            Image {
                visible: r.image !== ""; anchors.centerIn: parent
                width: Theme.iconSizeRow + Theme.gapSmall * 2; height: width
                source: r.image; asynchronous: true; smooth: true
                sourceSize: Qt.size(width * 2, height * 2); fillMode: Image.PreserveAspectFit
            }
        }
        ColumnLayout {
            Layout.fillWidth: true
            spacing: 0
            Label {
                text: r.shownText; textFormat: Text.StyledText
                strong: r.current; color: r.hot ? Theme.c.primary : Theme.c.text
                elide: Text.ElideRight; Layout.fillWidth: true
            }
            Note { visible: r.detail !== ""; text: r.detail; elide: Text.ElideRight; Layout.fillWidth: true }
        }
        Label { visible: r.trailing !== ""; text: r.trailing; color: r.current ? Theme.c.primary : Theme.c.text_dim; font.pixelSize: Theme.fontSub }
    }
    MouseArea {
        id: area
        anchors.fill: parent; enabled: !r.separator
        hoverEnabled: true; cursorShape: Qt.PointingHandCursor
        onEntered: r.hovered()
        onClicked: r.clicked()
    }
}
