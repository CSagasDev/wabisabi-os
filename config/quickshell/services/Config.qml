pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io

// Preferences from wabi.conf (written by the Settings screens through scripts/wabi-set). One single reader
// for the whole desktop; when the file changes they apply right away. If it does not exist, the factory values apply.
// It lives where the scripts leave it: $XDG_CONFIG_HOME/wabi (in test mode, the project's config/).
// /etc/wabi.conf (written by the installer) holds the factory values: it is read first and the user's file wins.
// Same order as setting() in scripts/wabi-common. If /etc/wabi.conf does not exist, nothing changes.
// Keys: language=es|en · clock=24h|12h · week_start=monday…sunday · workspaces=1…10 · lock=password|no-password|none
Singleton {
    id: config
    // Wabi's own folder: WABI_CONFIG (scripts/wabi-start points it to the project's config/wabi), or
    // $XDG_CONFIG_HOME/wabi (the test box: the project's config/), or ~/.config/wabi
    readonly property string file: (Quickshell.env("WABI_CONFIG") || ((Quickshell.env("XDG_CONFIG_HOME") || (Quickshell.env("HOME") + "/.config")) + "/wabi")) + "/wabi.conf"
    readonly property string factoryFile: Quickshell.env("WABI_FACTORY_CONF") || "/etc/wabi.conf"
    property var values: ({})            // the user's keys: key → value, the first line of each key wins
    property var factoryValues: ({})     // the same, from /etc/wabi.conf

    // Old Spanish keys and values, still read during the transition (the new key wins)
    readonly property var legacyKeys: ({ week_start: "semana", clock: "hora", workspaces: "espacios", lock: "bloqueo" })
    readonly property var legacyValues: ({ lunes: "monday", martes: "tuesday", miercoles: "wednesday", jueves: "thursday",
                                           viernes: "friday", sabado: "saturday", domingo: "sunday", "24": "24h", "12": "12h",
                                           "con-contrasena": "password", "sin-contrasena": "no-password", "sin-bloqueo": "none" })
    function lookup(map, key) {
        let v = map[key];
        if ((v === undefined || v === "") && legacyKeys[key] !== undefined) {
            v = map[legacyKeys[key]];
            if (v !== undefined && key !== "workspaces" && legacyValues[v] !== undefined) v = legacyValues[v];
        }
        return v !== undefined && v !== "" ? v : undefined;
    }
    // the user's value, else the factory one, else the fallback
    function value(key, fallback) {
        const v = lookup(values, key);
        if (v !== undefined) return v;
        const f = lookup(factoryValues, key);
        return f !== undefined ? f : fallback;
    }
    function parse(text) {
        const n = {};
        text.split("\n").forEach(l => {
            const m = /^([A-Za-z0-9_-]+)=(.*)$/.exec(l.trim());
            if (m && !(m[1] in n)) n[m[1]] = m[2].trim();
        });
        return n;
    }

    // language=es|en → the language of every text (i18n/<language>.json); Spanish if missing or odd
    readonly property string language: /^[A-Za-z_-]+$/.test(value("language", "es")) ? value("language", "es") : "es"
    // workspaces=N → how many fixed workspaces the bar shows (9)
    readonly property int workspaces: Math.max(1, parseInt(value("workspaces", "9")) || 9)
    // clock=24h|12h → format of every time the desktop shows (24h)
    readonly property var wallpaperDirs: value("wallpaper_dirs", "").split(":").filter(x => x !== "")   // scripts/wabi-wallpaper-dirs
    readonly property string lockMode: value("lock", "password")          // password · no-password · none
    readonly property string lockStyle: value("lock_style", "serene")     // serene · poster
    readonly property bool clock12: value("clock", "24h") === "12h"
    // week_start=monday…sunday → day the calendar week starts on, as getDay(): 0 = Sunday (sunday)
    readonly property int weekStart: {
        const i = ["sunday", "monday", "tuesday", "wednesday", "thursday", "friday", "saturday"].indexOf(value("week_start", "sunday"));
        return i < 0 ? 0 : i;
    }

    FileView {
        path: config.factoryFile
        printErrors: false               // most laptops have no factory file yet
        onLoaded: config.factoryValues = config.parse(text())
        onLoadFailed: config.factoryValues = ({})
    }

    FileView {
        path: config.file
        watchChanges: true
        printErrors: false               // if it does not exist that is no error: the factory values stay
        onFileChanged: reload()
        onLoaded: config.values = config.parse(text())
        onLoadFailed: config.values = ({})
    }
}
