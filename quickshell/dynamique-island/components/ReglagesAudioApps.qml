pragma ComponentBehavior: Bound

import QtQuick
import Quickshell.Services.Pipewire
import "../Singletons"

/**
 * Onglet « Applis » de Réglages › Son (l'interrupteur du micro est dans l'onglet « Son »).
 *  - APPLIS QUI ÉCOUTENT : chaque appli qui a le micro ouvert (Brave, Signal…) avec son propre interrupteur et son volume ;
 *  - SONS DES APPLIS : chaque appli qui joue du son, coupée ou réglée séparément.
 * WirePlumber retient le volume et le muet de chaque appli : le réglage revient tout seul à sa prochaine ouverture.
 * Les listes se remplissent d'elles-mêmes : une appli apparaît dès qu'elle ouvre le micro ou joue du son.
 */
Column {
    id: page

    property string tab: ""

    width: parent ? parent.width : 0
    spacing: Ui.pageGap

    readonly property var nodes: Pipewire.nodes.values
    /** Applis qui ont le micro ouvert (flux d'entrée) — hors filtre anti-bruit, qui est interne au système. */
    readonly property var listeners: page.nodes.filter(function (n) {
        if (!n || !n.isStream || n.isSink || !n.audio) return false;
        var p = n.properties || {};
        if (p["media.class"] && p["media.class"] !== "Stream/Input/Audio") return false;
        return (n.name || "").indexOf("rnnoise") < 0 && (p["node.name"] || "").indexOf("rnnoise") < 0;
    })
    /** Applis qui jouent du son (flux de sortie). */
    readonly property var players: page.nodes.filter(function (n) {
        if (!n || !n.isStream || !n.isSink || !n.audio) return false;
        var p = n.properties || {};
        return !p["media.class"] || p["media.class"] === "Stream/Output/Audio";
    })
    function appName(n) {
        var p = n.properties || {};
        return p["application.name"] || n.description || n.name || "Appli";
    }

    // Sans suivi, volume et muet ne sont ni lus ni modifiables.
    PwObjectTracker { objects: page.listeners.concat(page.players) }

    // ── APPLIS QUI ÉCOUTENT ────────────────────────────────────────────
    ReglagesGroupe {
        title: "Applis qui utilisent le micro"

        SettingsRow {
            visible: page.listeners.length === 0
            name: "Aucune appli n'utilise le micro"
            status: "Elles apparaissent ici dès qu'elles l'ouvrent"
            icon: "mic-off"
            last: true
        }
        Repeater {
            model: page.listeners
            delegate: SettingsRow {
                id: lrow
                required property var modelData
                required property int index
                name: page.appName(lrow.modelData)
                status: lrow.modelData.audio && lrow.modelData.audio.muted ? "Micro coupé pour cette appli" : "Elle vous entend"
                icon: lrow.modelData.audio && lrow.modelData.audio.muted ? "mic-off" : "mic"
                last: lrow.index === page.listeners.length - 1
                Row {
                    spacing: 12
                    ReglagesSlider {
                        from: 0; to: 1; step: 0.01; continuous: true
                        format: function (v) { return Math.round(v * 1 * 100) + " %"; }
                        anchors.verticalCenter: parent.verticalCenter
                        trackWidth: 130
                        value: lrow.modelData.audio ? lrow.modelData.audio.volume : 0
                        onCommitted: (v) => { if (lrow.modelData.audio) lrow.modelData.audio.volume = v; }
                    }
                    LinkToggle {
                        anchors.verticalCenter: parent.verticalCenter
                        on: !!(lrow.modelData.audio && !lrow.modelData.audio.muted)
                        onToggled: if (lrow.modelData.audio) lrow.modelData.audio.muted = !lrow.modelData.audio.muted
                    }
                }
            }
        }
    }

    // ── SONS DES APPLIS ────────────────────────────────────────────────
    ReglagesGroupe {
        title: "Sons des applis"

        SettingsRow {
            visible: page.players.length === 0
            name: "Aucune appli ne joue de son"
            status: "Elles apparaissent ici dès qu'elles en jouent"
            icon: "speaker-off"
            last: true
        }
        Repeater {
            model: page.players
            delegate: SettingsRow {
                id: prow
                required property var modelData
                required property int index
                name: page.appName(prow.modelData)
                status: prow.modelData.audio && prow.modelData.audio.muted ? "Son coupé" : ""
                icon: prow.modelData.audio && prow.modelData.audio.muted ? "speaker-off" : "speaker"
                last: prow.index === page.players.length - 1
                Row {
                    spacing: 12
                    ReglagesSlider {
                        from: 0; to: 1; step: 0.01; continuous: true
                        format: function (v) { return Math.round(v * 1 * 100) + " %"; }
                        anchors.verticalCenter: parent.verticalCenter
                        trackWidth: 130
                        value: prow.modelData.audio ? prow.modelData.audio.volume : 0
                        onCommitted: (v) => { if (prow.modelData.audio) prow.modelData.audio.volume = v; }
                    }
                    LinkToggle {
                        anchors.verticalCenter: parent.verticalCenter
                        on: !!(prow.modelData.audio && !prow.modelData.audio.muted)
                        onToggled: if (prow.modelData.audio) prow.modelData.audio.muted = !prow.modelData.audio.muted
                    }
                }
            }
        }
    }
}
