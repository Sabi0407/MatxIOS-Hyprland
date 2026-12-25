pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io

/**
 * Compte à rebours avant extinction / redémarrage, affiché au centre de l'île (PowerCountdownCard).
 * Lancé par multi-tap.sh (IPC `powerCountdown <action> <secondes>`), qui attend lui-même la fin du délai : il n'exécute
 * l'action que si le fichier $XDG_RUNTIME_DIR/multi-tap/pending existe encore. Annuler = supprimer ce fichier.
 * N'importe quelle touche (ou un clic) annule ; l'île prend le clavier en exclusif le temps du compte à rebours.
 */
Singleton {
    id: root

    readonly property string pendingFile: (Quickshell.env("XDG_RUNTIME_DIR") || "/tmp") + "/multi-tap/pending"

    property bool active: false
    property string action: "off"
    property string mon: ""
    property real total: 5
    property double startedAt: 0
    /** Secondes restantes, en continu (anneau fluide). */
    property real left: 5
    readonly property int whole: Math.max(0, Math.ceil(left))
    /** Heure à laquelle l'action part (affichée sur la capsule, au format de l'horloge de l'île). */
    readonly property var endsAt: new Date(startedAt + total * 1000)
    readonly property string title: action === "reboot" ? "Redémarrage" : "Extinction"

    function start(act, secs, monitor) {
        root.action = act === "reboot" ? "reboot" : "off";
        root.total = Math.max(1, secs);
        root.mon = monitor || "";
        root.startedAt = Date.now();
        root.left = root.total;
        root.active = true;
    }

    /** Ferme la carte sans toucher au fichier (l'action est partie, ou le script a déjà annulé). */
    function close() { root.active = false; }

    /** Annulation par l'utilisateur : le script voit disparaître `pending` et n'exécute rien. */
    function cancel() {
        if (!root.active) return;
        root.active = false;
        rm.command = ["rm", "-f", root.pendingFile];
        rm.running = true;
    }

    Timer {
        interval: 40
        repeat: true
        running: root.active
        onTriggered: {
            root.left = Math.max(0, root.total - (Date.now() - root.startedAt) / 1000);
            if (root.left <= 0) root.active = false;
        }
    }
    Process { id: rm }
}
