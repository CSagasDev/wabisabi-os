import QtQuick
import QtQuick.Layouts

// an app's keys, in a panel that stays open on the right while you work (the content makes room for it). Its ⌨
// button or F1 opens and closes it; nothing else does, so it stays while it is wanted. Put it in a RowLayout next to
// the content; the app keeps `shown` (and remembers it for the next time).
// groups: [{ title: "Archivo", keys: [{ keys: ["Ctrl", "S"], text: "guardar" }, …] }, …]
Rectangle {
    id: ks
    property var groups: []
    property string title: "Atajos"           // in the app's language
    property bool shown: false
    function toggle() { shown = !shown }

    Layout.fillHeight: true
    Layout.preferredWidth: shown ? col.implicitWidth + Theme.panelPadding * 2 : 0
    Behavior on Layout.preferredWidth { NumberAnimation { duration: Theme.timeFade; easing.type: Theme.easing } }
    visible: Layout.preferredWidth > 1
    opacity: shown ? 1 : 0
    Behavior on opacity { NumberAnimation { duration: Theme.timeFade } }
    radius: Theme.radiusCard
    color: Theme.fillCard
    border.width: Theme.borderWidth; border.color: Theme.lineIsland
    clip: true

    Flickable {
        anchors.fill: parent
        contentHeight: col.implicitHeight + Theme.panelPadding * 2
        boundsBehavior: Flickable.StopAtBounds
        clip: true
        ColumnLayout {
            id: col
            x: Theme.panelPadding; y: Theme.panelPadding
            spacing: Theme.gapLarge
            Heading { icon: "󰌌"; text: ks.title }
            Repeater {
                model: ks.groups
                ColumnLayout {
                    required property var modelData
                    spacing: Theme.gapMedium
                    Note { text: modelData.title.toUpperCase(); font.letterSpacing: 2; color: Theme.c.primary; Layout.topMargin: Theme.gapSmall }
                    Repeater {
                        model: modelData.keys
                        RowLayout {
                            required property var modelData
                            spacing: Theme.gapMedium
                            Row {
                                spacing: Theme.gapTiny
                                Layout.preferredWidth: Theme.sealSize * 2.8
                                Repeater { model: modelData.keys; Keycap { required property string modelData; text: modelData } }
                            }
                            Label { text: modelData.text.charAt(0).toUpperCase() + modelData.text.slice(1) }      // all alike
                        }
                    }
                }
            }
        }
    }
}
