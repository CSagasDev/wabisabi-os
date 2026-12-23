import QtQuick
import QtQuick.Layouts
import Wabi
import qs.services

// Hub ▸ Language: the language of the whole desktop (scripts/wabi-set language; it changes at once)
ColumnLayout {
    spacing: Theme.gapLarge
    Title { text: I18n.t("hub.page.language") }
    SettingCard {
        title: I18n.t("menu.language"); detail: I18n.t("hub.language.detail")
        Segmented {
            options: [{ value: "es", label: I18n.t("menu.language_es") }, { value: "en", label: I18n.t("menu.language_en") }]
            current: Config.language
            onChosen: v => System.run(System.script("wabi-set") + " language " + v)
        }
    }
}
