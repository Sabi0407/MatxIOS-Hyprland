pragma Singleton
import QtQuick
import Quickshell

/**
 * Rappel « Débranchez le chargeur » (remplace ~/.config/Scripts/system/alimentation/battery_notify.sh) : quand la charge
 * atteint la limite choisie (tuile « Charge max », /etc/battery-charge-limit ; 85 % par défaut, rien à 100 %), une seule
 * notification par charge. Les alertes de batterie faible (15 / 10 / 5 / 3 %) restent la carte centrée de shell.qml.
 * Rien au démarrage de l'île : seul un franchissement de la limite pendant la session notifie.
 */
Singleton {
    id: root

    readonly property bool ready: true
    readonly property int limit: ChargeLimit.saved > 0 ? ChargeLimit.saved : 85

    /** Dernier niveau vu (-1 = pas encore de mesure) et alerte déjà envoyée pour cette charge. */
    property int last: -1
    property bool notified: false

    function check() {
        if (!Battery.present) return;
        var pct = Battery.pct;
        if (Battery.discharging) {
            root.notified = false;
            root.last = pct;
            return;
        }
        if (root.limit < 100 && pct >= root.limit) {
            // Franchissement observé (niveau précédent connu et sous la limite) : une seule notification par charge.
            if (!root.notified && root.last >= 0 && root.last < root.limit) {
                root.notified = true;
                Quickshell.execDetached(["notify-send", "-a", "Batterie", "-i", "battery-level-90-charged-symbolic",
                    "Débranchez le chargeur", pct + " % — seuil de charge atteint"]);
            }
        } else {
            root.notified = false;
        }
        root.last = pct;
    }

    Connections {
        target: Battery
        function onPctChanged() { root.check(); }
        function onStateChanged() { root.check(); }
    }
    Timer { interval: 60000; running: true; repeat: true; onTriggered: root.check() }
    Component.onCompleted: root.check()
}
