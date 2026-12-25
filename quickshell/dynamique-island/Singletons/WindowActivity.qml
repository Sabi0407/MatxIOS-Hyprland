pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Hyprland

/**
 * Suivi "dernière activation" des fenêtres et bureaux, par évènements bruts
 * Hyprland (Hyprland.onRawEvent) plutôt que par sondage périodique ou les
 * propriétés .activated/.focused des modèles Quickshell.Hyprland — ces
 * dernières ne sont PAS fiables pour ce genre de suivi réactif (voir
 * Workspaces.qml/components, même constat documenté dans la mémoire du
 * projet) ; le flux d'évènements bruts lui-même, en revanche, EST fiable
 * (vérifié en direct : activewindowv2/workspacev2 arrivent systématiquement
 * à chaque changement réel). Utilisé par la vue d'ensemble pour le badge
 * "inactif depuis" (fenêtres) et le tri par activité récente (bureaux).
 *
 * Formats confirmés empiriquement (hyprctl switch réel, pas une supposition) :
 *   activewindowv2 >> ADDRESS           (sans le préfixe "0x")
 *   workspacev2    >> "ID,NOM"
 */
Singleton {
    id: root

    property var lastActive: ({})     // adresse ("0x...") -> epoch ms
    property var wsLastActive: ({})   // id de bureau -> epoch ms

    function touchWin(addr) {
        var copy = Object.assign({}, root.lastActive);
        copy[addr] = Date.now();
        root.lastActive = copy;
    }
    function touchWs(id) {
        var copy = Object.assign({}, root.wsLastActive);
        copy[id] = Date.now();
        root.wsLastActive = copy;
    }

    Connections {
        target: Hyprland
        function onRawEvent(event) {
            if (event.name === "activewindowv2") {
                var addr = (event.data || "").trim();
                if (addr.length > 0)
                    root.touchWin(addr.indexOf("0x") === 0 ? addr : "0x" + addr);
            } else if (event.name === "workspacev2") {
                var id = parseInt((event.data || "").split(",")[0]);
                if (!isNaN(id))
                    root.touchWs(id);
            }
        }
    }

    /** Minutes depuis la dernière activation de cette fenêtre, -1 si jamais
     *  vue depuis le démarrage de Quickshell (pas assez d'info pour afficher
     *  quoi que ce soit — mieux vaut rien qu'un chiffre inventé). */
    function minutesSince(address) {
        if (!address)
            return -1;
        var full = address.indexOf("0x") === 0 ? address : "0x" + address;
        var t = root.lastActive[full];
        if (!t)
            return -1;
        return Math.floor((Date.now() - t) / 60000);
    }

    /** 0 si ce bureau n'a jamais été actif depuis le démarrage de Quickshell
     *  (le tri le renvoie alors en fin de liste, ce qui est le comportement
     *  voulu — "jamais revisité" est la définition même de "le moins
     *  récent"). */
    function wsActivityRank(id) {
        return root.wsLastActive[id] || 0;
    }
}
