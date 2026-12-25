pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Services.Pipewire

/**
 * Micro utilisé : flux PipeWire de capture audio (Stream/Input/Audio) en
 * cours, hors captures de la sortie (visualiseurs, enregistreur d'écran qui
 * prend le son du système : stream.capture.sink). Coupure / remise du micro
 * par défaut au clic sur la bulle.
 */
Singleton {
    id: root

    readonly property var streams: Pipewire.nodes.values.filter(function (n) {
        if (!n || !n.isStream || n.isSink || !n.audio) return false;
        var p = n.properties || {};
        if (p["media.class"] && p["media.class"] !== "Stream/Input/Audio") return false;
        if (p["stream.capture.sink"] === "true") return false;
        // Filtres PipeWire (micro anti-bruit RNNoise…) : écoutent le micro
        // en permanence pour le traiter, ce n'est pas une appli.
        if ((p["node.name"] || "").indexOf("capture.") === 0 || p["node.passive"] === "true") return false;
        return true;
    })
    readonly property bool active: streams.length > 0
    /** Noms des applications qui écoutent (sans doublon). */
    readonly property var apps: {
        var seen = {}, out = [];
        for (var i = 0; i < streams.length; i++) {
            var p = streams[i].properties || {};
            var a = p["application.name"] || p["node.name"] || "Application";
            if (!seen[a]) { seen[a] = true; out.push(a); }
        }
        return out;
    }
    readonly property var source: Pipewire.defaultAudioSource
    readonly property bool muted: source && source.audio ? source.audio.muted : false

    function toggleMute() {
        if (source && source.audio)
            source.audio.muted = !source.audio.muted;
    }

    PwObjectTracker {
        objects: Pipewire.nodes.values.filter(function (n) { return n && n.isStream; }).concat(root.source ? [root.source] : [])
    }
}
