import QtQuick
import QtQuick.Layouts
import Quickshell.Io
import Wabi
import qs.services

// Hub ▸ Lock screen: what happens when locking (password, no password, no lock) and the style of the screen, with a
// preview that locks nothing (Lock.qml). The choices go to wabi.conf: lock= and lock_style=.
ColumnLayout {
    id: page
    spacing: Theme.gapLarge
    function set(key, value) { System.run(System.script("wabi-set") + " " + key + " " + value) }
    function preview(style) { System.run("qs -p '" + System.root + "/config/quickshell/shell.qml' ipc call lock preview " + style) }
    readonly property var styles: ["serene", "poster"]
    property string part: "style"            // "style" (Personalize) · "mode" (Settings: with or without password)

    Title { text: I18n.t(page.part === "style" ? "hub.page.lockstyle" : "hub.page.security") }

    SettingCard {
        visible: page.part === "mode"
        title: I18n.t("hub.lock.mode"); detail: I18n.t("hub.lock.mode_detail")
        Segmented {
            options: [{ value: "password", label: I18n.t("hub.lock.mode_password") },
                      { value: "no-password", label: I18n.t("hub.lock.mode_nopassword") },
                      { value: "none", label: I18n.t("hub.lock.mode_none") }]
            current: Config.lockMode
            onChosen: v => page.set("lock", v)
        }
    }

    // entering at power on: straight into Wabi, locked (scripts/wabi-autologin; greetd, like Omarchy). It asks for the
    // administrator's password (polkit); the test box only shows it (it would change the laptop's real login)
    property string autologin: "off"
    Process {
        id: readAutologin
        running: page.part === "mode"
        command: [System.script("wabi-autologin"), "status"]
        stdout: StdioCollector { onStreamFinished: page.autologin = text.trim() }
    }
    Process {
        id: setAutologin
        stdout: StdioCollector { onStreamFinished: { if (text.trim()) System.run("notify-send -a Wabi 'Wabi' " + JSON.stringify(text.trim())); readAutologin.running = true } }
        stderr: StdioCollector { onStreamFinished: if (text.trim()) System.run("notify-send -a Wabi 'Wabi' " + JSON.stringify(text.trim().split("\n").pop())) }
    }
    SettingCard {
        visible: page.part === "mode"
        title: I18n.t("hub.lock.autologin"); detail: I18n.t("hub.lock.autologin_detail")
        SettingRow {
            label: I18n.t("hub.lock.autologin_row")
            detail: System.test ? I18n.t("hub.lock.autologin_test") : I18n.t(page.autologin === "on" ? "hub.lock.autologin_on" : "hub.lock.autologin_off")
            Toggle {
                active: page.autologin === "on"
                onClicked: {
                    if (System.test) { System.run("notify-send -a Wabi 'Wabi' " + JSON.stringify(I18n.t("autologin.not_test"))); return }
                    setAutologin.command = ["pkexec", System.script("wabi-autologin"), page.autologin === "on" ? "off" : "on"];
                    setAutologin.running = true;
                }
            }
        }
    }

    SettingCard {
        visible: page.part === "style"
        title: I18n.t("hub.lock.style"); detail: I18n.t("hub.lock.gallery_detail")
        Flow {
            Layout.fillWidth: true
            spacing: Theme.gapLarge
            Repeater {
                model: page.styles
                LockThumb {
                    required property string modelData
                    style: modelData
                    onUse: if (Config.lockStyle !== modelData) page.set("lock_style", modelData)
                    onTryIt: page.preview(modelData)
                }
            }
        }
        Note { text: I18n.t("hub.lock.note"); Layout.fillWidth: true; wrapMode: Text.WordWrap }
    }
}
