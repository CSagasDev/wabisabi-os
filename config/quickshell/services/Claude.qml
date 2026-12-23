pragma Singleton
import QtQuick
import Wabi
import Quickshell
import Quickshell.Io

// Claude Code usage for the bar and its panel: open sessions and usage of the session, the week and the model
// (scripts/wabi-agents json). The bar asks the script every minute and the panel, while open, every 15 s; the script
// decides whether the server is really asked (cache of 2 min, 1 min near a limit, never more than once every 15 s).
// The panel asks for a fresh answer when it opens: refresh(true).
// Levels: session normal < 60 %, amber 60–79, red ≥ 80 · week normal < 70 %, amber 70–89, red ≥ 90.
Singleton {
    id: cl
    property var usage: ({ agents: [], count: 0, sessions: [], session: { pct: 0, known: false, reset: "" },
                          week: { pct: 0, known: false, reset: "" }, model: { pct: 0, known: false, reset: "", name: "" } })

    // is there an agent in this computer? The bar shows its icon only then (the script looks every minute)
    readonly property bool installed: (usage.agents || []).length > 0

    // the user's own picture for its icon, if there is one ("" = the generic robot)
    property string ownImage: ""
    Process {
        running: true
        command: ["sh", "-c", 'for f in "$0"/agent.svg "$0"/agent.png; do [ -f "$f" ] && { printf %s "$f"; break; }; done', System.config]
        stdout: StdioCollector { onStreamFinished: cl.ownImage = text }
    }

    function levelOf(pct, amber, red) { return pct >= red ? "red" : (pct >= amber ? "amber" : "normal") }
    readonly property string sessionLevel: levelOf((usage.session && usage.session.pct) || 0, 60, 80)
    readonly property string weekLevel: levelOf((usage.week && usage.week.pct) || 0, 70, 90)
    function colorFor(level) { return level === "red" ? Theme.fixedRed : (level === "amber" ? Theme.amber : Theme.c.primary) }

    // "12 % · resets in 2 h 5 min" / "no data" (the reset arrives as "2 h 5 min" or "now")
    function limitText(w) {
        if (!w || !w.known) return I18n.t("agents.no_data");
        if (!w.reset) return I18n.t("agents.pct", w.pct);
        return I18n.t("agents.pct_reset", w.pct, w.reset === "now" ? I18n.t("agents.reset_now") : w.reset);
    }
    readonly property string sessionText: I18n.t("agents.session", limitText(usage.session))
    readonly property string weekText: I18n.t("agents.week", limitText(usage.week))
    readonly property string modelText: usage.model && usage.model.name ? I18n.t("agents.week_model", usage.model.name, limitText(usage.model))
                                                                       : I18n.t("agents.week_model_none")

    // for the logo tooltip: what is high and its %; if nothing, both
    readonly property string summary: {
        const high = [];
        if (sessionLevel !== "normal") high.push(I18n.t("agents.tip_session", (usage.session && usage.session.pct) || 0));
        if (weekLevel !== "normal") high.push(I18n.t("agents.tip_week", (usage.week && usage.week.pct) || 0));
        return high.length ? high.join(" · ")
                           : I18n.t("agents.tip_all", (usage.session && usage.session.pct) || 0, (usage.week && usage.week.pct) || 0);
    }

    property bool freshQueued: false      // a fresh answer was asked for while another one was being read
    Process {
        id: reader
        command: [System.script("wabi-agents"), "json"]
        stdout: StdioCollector { onStreamFinished: { try { cl.usage = JSON.parse(text) } catch (e) {} } }
        onExited: if (cl.freshQueued) { cl.freshQueued = false; cl.refresh(true) }
    }
    // fresh = true: skip the script's cache (the panel just opened); it still never asks the server more than once every 15 s
    function refresh(fresh) {
        if (reader.running) { if (fresh) freshQueued = true; return }
        reader.command = fresh ? [System.script("wabi-agents"), "json", "--fresh"] : [System.script("wabi-agents"), "json"];
        reader.running = true;
    }
    Timer { interval: 60000; running: true; repeat: true; triggeredOnStart: true; onTriggered: cl.refresh(false) }
}
