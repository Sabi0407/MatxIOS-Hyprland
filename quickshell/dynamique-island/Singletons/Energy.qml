pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io

/**
 * Profils d'énergie (tuile « Énergie » de la carte wifi) :
 *   power-saver  🍃 Économie     : processeur économe, luminosité 40 %
 *   balanced     ⚖️ Équilibré    : processeur normal, luminosité 70 %, effets activés
 *   performance  ⚡ Performance  : processeur à fond, luminosité 100 %, effets activés
 * Processeur via power-profiles-daemon, lu et écrit directement sur D-Bus (busctl, sans mot de passe) :
 * l'ancien `powerprofilesctl` (Python) plantait à sa fermeture (core dump à chaque erreur de GLib/Python).
 * (effets Hyprland jamais touchés). La nuit (21 h → 9 h), la luminosité n'est pas changée (24/12/2026).
 * Le profil réel est relu toutes les 10 s (il peut changer ailleurs).
 */
Singleton {
    id: root

    readonly property var order: ["power-saver", "balanced", "performance"]
    readonly property var labels: ({ "power-saver": "Économie", "balanced": "Équilibré", "performance": "Performance" })
    readonly property var glyphs: ({ "power-saver": "leaf", "balanced": "gauge", "performance": "bolt" })
    readonly property var brightness: ({ "power-saver": 40, "balanced": 70, "performance": 100 })

    property string profile: "balanced"
    readonly property string label: labels[profile] || profile
    readonly property string glyph: glyphs[profile] || "gauge"

    /** Nuit, de 21 h à 9 h : changer de profil ne touche pas à la luminosité (revenir en Équilibré le soir remontait
     *  l'écran à 70 %). Fonction et non propriété : une liaison sur l'heure ne se réévaluerait pas. */
    function nuit() {
        var h = new Date().getHours();
        return h >= 21 || h < 9;
    }

    function next() {
        var i = order.indexOf(profile);
        set(order[(i + 1) % order.length]);
    }
    function set(p) {
        root.profile = p;
        // Les effets Hyprland (flou, transparence, animations) restent
        // toujours actifs : le profil ne règle que le processeur et la
        // luminosité (les couper en Économie déplaisait).
        Quickshell.execDetached(["busctl", "--system", "set-property", "net.hadess.PowerProfiles", "/net/hadess/PowerProfiles",
                                 "net.hadess.PowerProfiles", "ActiveProfile", "s", p]);
        if (!root.nuit())
            Devices.setBacklight(root.brightness[p]);
        settle.restart();
    }

    Process {
        id: getProc
        running: true
        command: ["busctl", "--system", "get-property", "net.hadess.PowerProfiles", "/net/hadess/PowerProfiles",
                  "net.hadess.PowerProfiles", "ActiveProfile"]
        stdout: StdioCollector {
            onStreamFinished: {
                // Réponse : s "balanced"
                var m = this.text.match(/"([^"]+)"/);
                var p = m ? m[1] : "";
                if (root.order.indexOf(p) >= 0) root.profile = p;
            }
        }
    }
    Timer { id: settle; interval: 1500; onTriggered: getProc.running = true }
    Timer { interval: 10000; running: true; repeat: true; onTriggered: if (!getProc.running) getProc.running = true }
}
