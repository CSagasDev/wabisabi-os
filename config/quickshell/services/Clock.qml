pragma Singleton
import QtQuick
import Quickshell

// The time for the bar, the calendar and the "N min ago" of notifications, in the Wabi language. Every time
// the desktop shows goes through timeOf(), which respects clock=24h|12h of wabi.conf (Config service).
// Day and month names come from i18n (weekday.N, month.N…); the functions take JS numbers: getDay() (0 = Sunday)
// and getMonth() (0 = January).
Singleton {
    id: clock
    property date now: new Date()
    Timer { interval: 1000; running: true; repeat: true; onTriggered: clock.now = new Date() }

    function weekdayName(jsDay) { return I18n.t("weekday." + (jsDay === 0 ? 7 : jsDay)) }
    function weekdayShort(jsDay) { return I18n.t("weekday_short." + (jsDay === 0 ? 7 : jsDay)) }
    function weekdayMin(jsDay) { return I18n.t("weekday_min." + (jsDay === 0 ? 7 : jsDay)) }
    function monthName(m) { return I18n.t("month." + (m + 1)) }
    function monthShort(m) { return I18n.t("month_short." + (m + 1)) }

    readonly property string text: {
        const d = clock.now;
        return I18n.t("clock.bar_text", timeOf(d), weekdayShort(d.getDay()), d.getDate(), monthShort(d.getMonth()));
    }
    // the bar shows them apart: the time in bold and the date dimmer ("10:16" "mié 16 dic")
    readonly property string time: timeOf(clock.now)
    readonly property string date: I18n.t("clock.bar_date", weekdayShort(clock.now.getDay()), clock.now.getDate(), monthShort(clock.now.getMonth()))
    // 24 h: "15:45" · 12 h: "3:45 p. m." (no zero in front; non-breaking spaces, so "p." does not end a
    // line and "m." start the next one)
    function timeOf(d) {
        if (!Config.clock12) return Qt.formatTime(d, "HH:mm");
        const h = d.getHours(), m = d.getMinutes();
        return ((h + 11) % 12 + 1) + ":" + (m < 10 ? "0" : "") + m + " " + I18n.t(h < 12 ? "clock.am" : "clock.pm");
    }
    function ago(ms) {
        const m = Math.floor((clock.now - ms) / 60000);
        return m < 1 ? I18n.t("time.now") : (m < 60 ? I18n.t("time.minutes_ago", m) : I18n.t("time.hours_ago", Math.floor(m / 60)));
    }
}
