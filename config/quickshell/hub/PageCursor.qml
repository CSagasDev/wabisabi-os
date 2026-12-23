import QtQuick
import QtQuick.Layouts
import Quickshell.Io
import Wabi
import qs.services

// Hub ▸ Personalize ▸ Cursor: the installed pointers (scripts/wabi-cursor list) and their size. Inside the test it is
// only saved (the pointer on screen is Omarchy's); Wabi puts it.
ColumnLayout {
    id: page
    spacing: Theme.gapLarge
    property var cursors: []
    readonly property string current: Config.value("cursor", "MinimalisticV3-Dark-Outline")
    readonly property string size: Config.value("cursor_size", "24")
    function set(name, size) { System.run(System.script("wabi-cursor") + " set '" + name + "' " + size) }
    Process {
        running: true
        command: [System.script("wabi-cursor"), "list"]
        stdout: StdioCollector { onStreamFinished: { try { page.cursors = JSON.parse(text) } catch (e) {} } }
    }

    Title { text: I18n.t("hub.page.cursor") }
    SettingCard {
        title: I18n.t("hub.cursor.which"); detail: I18n.t("hub.cursor.which_detail")
        Repeater {
            model: page.cursors
            ListRow {
                required property var modelData
                icon: "󰇀"; text: modelData.name
                detail: modelData.name === page.current ? I18n.t("hub.lock.in_use") : ""
                highlighted: modelData.name === page.current
                onClicked: page.set(modelData.name, page.size)
            }
        }
        Note {
            visible: page.cursors.some(c => c.name.indexOf("MinimalisticV3") === 0)
            text: I18n.t("hub.cursor.credit"); Layout.fillWidth: true; wrapMode: Text.WordWrap
        }
    }
    SettingCard {
        title: I18n.t("hub.cursor.size")
        Segmented {
            options: ["24", "32", "40", "48"].map(x => ({ value: x, label: x }))
            current: page.size
            onChosen: v => page.set(page.current || "Adwaita", v)
        }
    }
    Note { visible: System.test; text: I18n.t("hub.displays.test_note"); Layout.fillWidth: true; wrapMode: Text.WordWrap }
}
