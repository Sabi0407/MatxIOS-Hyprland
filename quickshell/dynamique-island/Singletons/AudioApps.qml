pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Services.Pipewire

/**
 * Applis qui jouent du son (flux de sortie PipeWire) pour les volumes par
 * appli de la carte wifi et de l'OSD du volume : liste, nom lisible et
 * icône du lanceur. Le suivi (PwObjectTracker) est porté ici, sans lui
 * volume et muet des flux ne sont ni lus ni modifiables.
 */
Singleton {
    id: root

    /** Tous les flux de lecture PipeWire : une appli en ouvre souvent plusieurs (Brave : un par onglet qui joue du son). */
    readonly property var streams: Pipewire.nodes.values.filter(function (n) {
        // Flux de lecture = isSink vrai côté Quickshell (le flux de capture du
        // micro anti-bruit, lui, est faux).
        if (!n || !n.isStream || !n.isSink || !n.audio) return false;
        var p = n.properties || {};
        return !p["media.class"] || p["media.class"] === "Stream/Output/Audio";
    })

    function appKey(n) {
        var p = n ? (n.properties || {}) : {};
        return (p["application.process.binary"] || "") + "|" + (p["application.name"] || (n ? (n.description || n.name) : ""));
    }

    /** Une seule entrée par appli (le premier flux la représente) : un curseur par appli, pas par flux. */
    readonly property var apps: {
        var seen = {}, out = [];
        for (var i = 0; i < streams.length; i++) {
            var k = appKey(streams[i]);
            if (seen[k]) continue;
            seen[k] = true;
            out.push(streams[i]);
        }
        return out;
    }

    PwObjectTracker { objects: root.streams }

    /** Recopie volume et muet du flux représentant l'appli sur ses autres flux (le curseur agit sur tous les onglets). */
    function mirror(rep) {
        if (!rep || !rep.audio) return;
        var k = appKey(rep);
        for (var i = 0; i < streams.length; i++) {
            var s = streams[i];
            if (s === rep || !s.audio || appKey(s) !== k) continue;
            if (s.audio.muted !== rep.audio.muted) s.audio.muted = rep.audio.muted;
            if (Math.abs(s.audio.volume - rep.audio.volume) > 0.001) s.audio.volume = rep.audio.volume;
        }
    }

    Instantiator {
        model: root.apps
        delegate: QtObject {
            id: mir
            required property var modelData
            readonly property var conn: Connections {
                target: mir.modelData.audio
                function onVolumeChanged() { root.mirror(mir.modelData); }
                function onMutedChanged() { root.mirror(mir.modelData); }
            }
        }
    }

    function name(n) {
        var p = n ? (n.properties || {}) : {};
        return p["application.name"] || (n ? (n.description || n.name) : "") || "Appli";
    }

    /** Icône d'après le .desktop (application.id, binaire…), sinon le nom
     *  d'icône que l'appli annonce elle-même. */
    function icon(n) {
        var p = n ? (n.properties || {}) : {};
        var keys = [p["application.id"], p["pipewire.access.portal.app_id"], p["application.process.binary"],
                    p["application.icon-name"], p["application.icon_name"], p["application.name"]];
        // Cache : une seule recherche par appli tant que la liste des entrées de bureau ne change pas.
        var ck = keys.join("|");
        var c = root._iconCache;
        if (ck in c) return c[ck];
        var r = root._iconUncached(p, keys);
        if (DesktopEntries.applications.values.length > 0) c[ck] = r;
        return r;
    }

    property var _iconCache: ({})
    Connections {
        target: DesktopEntries.applications
        function onValuesChanged() { root._iconCache = ({}); }
    }

    function _iconUncached(p, keys) {
        for (var i = 0; i < keys.length; i++) {
            var k = keys[i];
            if (!k) continue;
            var e = DesktopEntries.byId(k) || DesktopEntries.byId(String(k).toLowerCase()) || DesktopEntries.heuristicLookup(k);
            if (e && e.icon) return Quickshell.iconPath(e.icon, true);
        }
        var ic = p["application.icon-name"] || p["application.icon_name"];
        return ic ? Quickshell.iconPath(ic, true) : "";
    }
}
