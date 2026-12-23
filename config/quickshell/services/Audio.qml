pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Services.Pipewire
import Quickshell.Services.Mpris

// Native sound (Pipewire): default output and microphone, apps that play and the music player (Mpris).
// Volume and music are real in the test too, as in eww.
Singleton {
    id: audio
    readonly property var output: Pipewire.defaultAudioSink
    readonly property var input: Pipewire.defaultAudioSource
    readonly property var apps: Pipewire.nodes.values.filter(n => n.isStream && n.audio && !n.isSink)
    // the devices, to choose which one sounds and which one listens (the panel shows them only when there is more than
    // one: plugging headphones in, for example). Choosing one makes it the default for everything.
    readonly property var outputs: Pipewire.nodes.values.filter(n => n.audio && n.isSink && !n.isStream)
    readonly property var inputs: Pipewire.nodes.values.filter(n => n.audio && !n.isSink && !n.isStream)
    function useOutput(n) { Pipewire.preferredDefaultAudioSink = n }
    function useInput(n) { Pipewire.preferredDefaultAudioSource = n }
    // without this Pipewire does not deliver its volume
    PwObjectTracker { objects: [audio.output, audio.input].concat(audio.apps) }

    readonly property real volume: output && output.audio ? output.audio.volume : 0
    readonly property bool muted: output && output.audio ? output.audio.muted : false
    readonly property string icon: muted || volume === 0 ? "󰝟" : (volume < 0.34 ? "󰕿" : (volume < 0.67 ? "󰖀" : "󰕾"))

    // microphone (for the indicator when it is muted or unmuted)
    readonly property bool micMuted: input && input.audio ? input.audio.muted : false
    readonly property string micIcon: micMuted ? "󰍭" : "󰍬"

    // nice name of an app from its id or its technical name (com.github.th-ch.youtube-music → YouTube Music)
    function appName(id) {
        if (!id) return "";
        const e = DesktopEntries.byId(id) || DesktopEntries.heuristicLookup(id);
        return (e && e.name) || id;
    }
    // name to show for a Pipewire node: its app's (.desktop) if found
    function nodeName(n) {
        if (!n) return "";
        const pr = n.properties || {};
        return appName(pr["application.name"] || "") || n.description || n.nickname || n.name || "";
    }
    // the one playing or, if none, the last one with a song
    readonly property var player: {
        const v = Mpris.players.values;
        for (let i = 0; i < v.length; i++) if (v[i].isPlaying) return v[i];
        for (let i = 0; i < v.length; i++) if (v[i].trackTitle) return v[i];
        return null;
    }
    // name of a player: by its .desktop if it says so; if not, by its "identity" (which is sometimes the technical id).
    // It is a function and not a property on purpose: searching apps makes Quickshell read and keep all of them (measured: ~20 MB more at startup),
    // so it is only called with the audio panel open.
    function playerName(r) {
        if (!r) return "";
        const de = r.desktopEntry;
        return de && (DesktopEntries.byId(de) || DesktopEntries.heuristicLookup(de)) ? appName(de) : appName(r.identity);
    }
}
