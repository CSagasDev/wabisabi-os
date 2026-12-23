import QtQuick
import Quickshell
import Quickshell.Io
import Wabi
import qs.services

// Wabi · the desktop's host of the shared theme: reads the three theme files, hands them to Theme (module Wabi) and
// does it again whenever one of them changes (new wallpaper, a value changed in Settings or with scripts/wabi-theme).
//   theme/defaults.json (factory) → the chosen style (theme/styles.json) → colors.scss (matugen) → the chosen palette
//   (theme/palettes.json) → $XDG_CONFIG_HOME/wabi/theme.json (the user's, wins)
// In test mode XDG_CONFIG_HOME is the project's config/, so the user's file is config/wabi/theme.json there.
Scope {
    id: src
    readonly property string userFile: (Quickshell.env("WABI_CONFIG") || ((Quickshell.env("XDG_CONFIG_HOME") || (Quickshell.env("HOME") + "/.config")) + "/wabi")) + "/theme.json"     // Wabi's own folder (see Config.qml)

    function apply() {
        Theme.applyTexts(defaults.text(), colors.text(), user.loaded ? user.text() : "", styles.text(), palettes.text());
    }

    FileView {
        id: defaults
        path: System.root + "/theme/defaults.json"
        blockLoading: true; watchChanges: true
        onFileChanged: reload()
        onLoaded: src.apply()
    }
    FileView {           // the styles of form (the factory brings only the base, "cristal") and the fixed palettes (none)
        id: styles
        path: System.root + "/theme/styles.json"
        blockLoading: true; watchChanges: true
        onFileChanged: reload()
        onLoaded: src.apply()
    }
    FileView {
        id: palettes
        path: System.root + "/theme/palettes.json"
        blockLoading: true; watchChanges: true
        onFileChanged: reload()
        onLoaded: src.apply()
    }
    // the wallpaper's colors (matugen writes them in WABI_STATE); the factory's until the first ones are there
    readonly property string generated: System.state + "/colors/colors.scss"
    FileView {
        id: colors
        path: src.generated
        blockLoading: true; watchChanges: true; printErrors: false
        onFileChanged: reload()
        onLoaded: src.apply()
        onLoadFailed: if (path === src.generated) { path = Quickshell.shellDir + "/colors.scss"; firstColors.start() }
    }
    Timer {
        id: firstColors
        interval: 2000; repeat: true
        onTriggered: probe.reload()
    }
    FileView {
        id: probe
        path: src.generated
        printErrors: false
        onLoaded: if (colors.path !== src.generated) { colors.path = src.generated; firstColors.stop() }
    }
    FileView {
        id: user
        path: src.userFile
        blockLoading: true; watchChanges: true; printErrors: false    // no theme.json = nothing changed by the user
        onFileChanged: reload()
        onLoaded: src.apply()
        onLoadFailed: src.apply()
    }
    Component.onCompleted: apply()

    // qs -p … ipc call theme get bar.position → the value the desktop is using now (JSON), to check a change arrived
    IpcHandler {
        target: "theme"
        function get(key: string): string {
            let v = Theme.d;
            for (const k of key.split(".")) v = (v === undefined || v === null) ? undefined : v[k];
            return JSON.stringify(v === undefined ? null : v);
        }
    }
}
