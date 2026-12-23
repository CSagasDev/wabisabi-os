pragma Singleton
import Quickshell

// The basics every piece shares: where Wabi lives, whether this is a test and how to run commands.
Singleton {
    // the same folder as P in scripts/wabi-common: WABI_ROOT, or the one this desktop runs from (…/config/quickshell)
    readonly property string root: Quickshell.env("WABI_ROOT") || Quickshell.shellDir.replace(/\/config\/quickshell\/?$/, "")
    // the user's files (WABI_CONFIG, as in scripts/wabi-common) and what Wabi generates (WABI_STATE)
    readonly property string config: Quickshell.env("WABI_CONFIG") || ((Quickshell.env("XDG_CONFIG_HOME") || Quickshell.env("HOME") + "/.config") + "/wabi")
    readonly property string state: Quickshell.env("WABI_STATE") || ((Quickshell.env("XDG_STATE_HOME") || Quickshell.env("HOME") + "/.local/state") + "/wabi")
    // WABI_TEST=1 → test inside Omarchy: its Quickshell already is the notification receiver, so here it is
    // not registered and sample notifications are used over IPC (set by scripts/wabi-desktop test)
    readonly property bool test: Quickshell.env("WABI_TEST") === "1"
    // WABI_NO_BAR=1 (only counts in test): the bars are not created, to try other pieces without the bar showing
    readonly property bool noBar: test && Quickshell.env("WABI_NO_BAR") === "1"
    readonly property bool noBattery: test && Quickshell.env("WABI_NO_BATTERY") === "1"     // test: as in a desktop computer
    readonly property string onlyScreen: test ? (Quickshell.env("WABI_ONLY_SCREEN") || "") : ""   // test: bars on one monitor only

    // without the desktop's memory tuning (MALLOC_CONF, see scripts/wabi-desktop): it is only meant for qs
    function run(cmd) { Quickshell.execDetached(["env", "-u", "MALLOC_CONF", "bash", "-c", cmd]) }
    function script(name) { return root + "/scripts/" + name }
}
