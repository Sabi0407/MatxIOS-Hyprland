pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Hyprland

/**
 * Suivi "dernière activation" des fenêtres, par évènements bruts
 * Hyprland (Hyprland.onRawEvent) plutôt que par sondage périodique ou les
 * propriétés .activated/.focused des modèles Quickshell.Hyprland — ces
 * dernières ne sont PAS fiables pour ce genre de suivi réactif (voir
 * Workspaces.qml/components, même constat documenté dans la mémoire du
 * projet) ; le flux d'évènements bruts lui-même, en revanche, EST fiable
 * (vérifié en direct : activewindowv2 arrive systématiquement
 * à chaque changement réel). Utilisé par la vue d'ensemble pour le badge
 * "inactif depuis".
 *
 * Format confirmé empiriquement :
 *   activewindowv2 >> ADDRESS           (sans le préfixe "0x")
 */
Singleton {
    id: root

    property var lastActive: ({})     // adresse ("0x...") -> epoch ms

    function touchWin(addr) {
        var copy = Object.assign({}, root.lastActive);
        copy[addr] = Date.now();
        root.lastActive = copy;
    }

    Connections {
        target: Hyprland
        function onRawEvent(event) {
            if (event.name === "activewindowv2") {
                var addr = (event.data || "").trim();
                if (addr.length > 0)
                    root.touchWin(addr.indexOf("0x") === 0 ? addr : "0x" + addr);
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
}
