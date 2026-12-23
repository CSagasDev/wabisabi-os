import QtQuick
import QtQuick.Layouts
import Wabi
import qs.services

// Hub ▸ Date and time: the first day of the week and the clock format (scripts/wabi-set; the desktop follows at once)
ColumnLayout {
    id: page
    spacing: Theme.gapLarge
    function set(key, value) { System.run(System.script("wabi-set") + " " + key + " " + value) }
    readonly property var days: ["sunday", "monday", "tuesday", "wednesday", "thursday", "friday", "saturday"]

    Title { text: I18n.t("hub.page.datetime") }
    SettingCard {
        title: I18n.t("datetime.title")
        SettingRow {
            label: I18n.t("datetime.week_start"); detail: I18n.t("datetime.week_hint")
            Segmented {
                // in the order of the week as the user starts it
                options: [0, 1, 2, 3, 4, 5, 6].map(i => {
                    const d = (Config.weekStart + i) % 7;
                    return { value: page.days[d], label: Clock.weekdayMin(d) };
                })
                current: page.days[Config.weekStart]
                onChosen: v => page.set("week_start", v)
            }
        }
        SettingRow {
            label: I18n.t("datetime.clock_format"); detail: I18n.t("datetime.clock_hint")
            Segmented {
                options: [{ value: "24h", label: I18n.t("datetime.clock_24") }, { value: "12h", label: I18n.t("datetime.clock_12") }]
                current: Config.clock12 ? "12h" : "24h"
                onChosen: v => page.set("clock", v)
            }
        }
    }
}
