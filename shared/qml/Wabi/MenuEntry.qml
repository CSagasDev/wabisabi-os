import QtQuick
import QtQuick.Layouts

// row of a menu (the tray icons' one). Same language as the list rows, but compact (30 high) and without a border,
// so a long menu does not turn into a fence: a soft fill at rest (so it can be noticed with light in front), the
// stronger fill + the primary text + the smile with the mouse over, bold when it is checked. A mark if it is a checkbox
// or an option, an image if the app gives one, the text and › if it opens another menu. Disabled = dim, no reaction.
// Separator = thin line, with air above and below.
Item {
    id: o
    property string text: ""
    property string image: ""
    property bool separator: false
    property bool isEnabled: true
    property int markKind: 0            // 0 nothing · 1 checkbox · 2 option (round)
    property bool checked: false
    property bool hasSubmenu: false
    signal clicked()
    Layout.fillWidth: true
    implicitHeight: separator ? Theme.separatorHeight : Theme.controlHeight
    readonly property bool hovered: ma.containsMouse && isEnabled && !separator

    Rectangle { visible: o.separator; y: Math.floor((parent.height - height) / 2); width: parent.width; height: Theme.borderWidth; color: Theme.lineCard }
    // the fill of the entry and its smile: the 30 of the row minus a little air between entries (28, even), centered
    Item {
        id: fillBox
        anchors { left: parent.left; right: parent.right; verticalCenter: parent.verticalCenter }
        height: Theme.controlHeight - Theme.gapTiny
        Rectangle {
            visible: !o.separator && o.isEnabled
            anchors.fill: parent
            radius: Theme.radiusControl
            color: o.hovered ? Theme.fillHover : Theme.fillCard
        }
        Smile { visible: o.hovered; radius: Theme.radiusControl }
    }
    RowLayout {
        visible: !o.separator
        anchors { fill: parent; leftMargin: Theme.gapLarge; rightMargin: Theme.gapLarge }
        spacing: Theme.gapMedium
        Item {
            visible: o.markKind !== 0
            implicitWidth: Theme.iconSizeBig; implicitHeight: Theme.iconSizeBig
            Centered {
                text: o.markKind === 1 ? (o.checked ? "󰄵" : "󰄱") : (o.checked ? "󰐾" : "󰐽")
                font.family: Theme.iconFont; font.pixelSize: Theme.iconSize
                color: !o.isEnabled ? Qt.alpha(Theme.c.text_dim, Theme.alphaDisabled) : (o.checked || o.hovered ? Theme.c.primary : Theme.c.text_dim)
            }
        }
        Image {
            visible: o.image !== ""
            source: o.image
            opacity: o.isEnabled ? 1 : Theme.alphaDisabled
            Layout.preferredWidth: Theme.iconSizeBig; Layout.preferredHeight: Theme.iconSizeBig
            sourceSize.width: 2 * Theme.iconSizeBig; sourceSize.height: 2 * Theme.iconSizeBig
            fillMode: Image.PreserveAspectFit
        }
        Label {
            text: o.text
            strong: o.checked
            elide: Text.ElideRight; Layout.fillWidth: true
            color: !o.isEnabled ? Qt.alpha(Theme.c.text_dim, Theme.alphaDisabled) : (o.hovered ? Theme.c.primary : Theme.c.text)
        }
        Item {
            visible: o.hasSubmenu
            implicitWidth: Theme.iconSizeBig; implicitHeight: Theme.iconSizeBig
            Centered { text: "󰅂"; font.family: Theme.iconFont; font.pixelSize: Theme.iconSize
                       color: o.hovered ? Theme.c.primary : Theme.c.text_dim }
        }
    }
    MouseArea {
        id: ma; anchors.fill: parent; hoverEnabled: true
        cursorShape: o.isEnabled && !o.separator ? Qt.PointingHandCursor : Qt.ArrowCursor
        onClicked: if (o.isEnabled && !o.separator) o.clicked()
    }
}
