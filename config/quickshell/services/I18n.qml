pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io

// Every text the user sees. They live in i18n/<language>.json (flat: "panel.key": "text"), Spanish is the base
// (i18n/es.json) and the language of wabi.conf (language=en…) goes on top: a key missing in it falls back to
// Spanish, and if even that is missing the key itself shows. In a text, {0}, {1}… are replaced by the arguments.
// Use:  text: I18n.t("wifi.title")    ·    I18n.t("battery.at_time", clock)
// It is a function that reads the dictionary, so a binding that uses it updates itself when the language changes.
// Add a language: copy i18n/en.json to i18n/<code>.json, translate it and set language=<code> in wabi.conf.
Singleton {
    id: i18n
    readonly property string dir: System.root + "/i18n"
    property var base: ({})               // i18n/es.json
    property var chosen: ({})             // i18n/<language>.json
    property bool ready: false            // the Spanish base has been read
    readonly property var strings: Object.assign({}, base, Config.language === "es" ? {} : chosen)

    function t(key, ...args) {
        if (!ready) return "";            // still reading: nothing is shown instead of a flash of raw keys
        let s = strings[key];
        if (typeof s !== "string") return key;
        for (let i = 0; i < args.length; i++) s = s.split("{" + i + "}").join(String(args[i]));
        return s;
    }

    // Text with a count: the key gets "_one" when n is 1 and "_many" otherwise.  I18n.tn("workspaces.count", n, n)
    function tn(key, n, ...args) { return t(key + (n === 1 ? "_one" : "_many"), ...args); }

    FileView {
        path: i18n.dir + "/es.json"
        watchChanges: true
        onFileChanged: reload()
        onLoaded: { try { i18n.base = JSON.parse(text()); i18n.ready = true } catch (e) { console.warn("i18n/es.json: " + e) } }
    }
    FileView {
        path: Config.language !== "es" ? i18n.dir + "/" + Config.language + ".json" : ""
        watchChanges: true
        printErrors: false                // a language without a file simply uses Spanish
        onFileChanged: reload()
        onLoaded: { try { i18n.chosen = JSON.parse(text()) } catch (e) { console.warn("i18n/" + Config.language + ".json: " + e) } }
        onLoadFailed: i18n.chosen = ({})
    }
}
