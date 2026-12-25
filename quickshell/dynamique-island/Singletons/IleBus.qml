pragma Singleton
import QtQuick
import Quickshell

/**
 * Appels de l'île vers ses propres commandes IPC (ipc/IslandIpc.qml) SANS lancer de processus : `IleBus.call("settingsPage",
 * ["ecrans"])` remplace `qs … ipc call dynamique-island settingsPage ecrans` (un processus qs par clic, ~25 ms). Comme l'ancien
 * appel détaché, la commande part au tour suivant de la boucle d'événements : le code qui suit l'appel (refermer une carte…)
 * s'exécute d'abord. Sans île branchée (banc d'essai, autre configuration Quickshell), repli sur `qs ipc call`.
 * Branché par ipc/IslandIpc.qml (handler = l'IpcHandler « dynamique-island »). 24/12/2026.
 */
Singleton {
    id: root
    /** IpcHandler de l'île, posé par ipc/IslandIpc.qml ; nul hors de l'île. */
    property var handler: null
    property var queue: []

    function call(fn, args) {
        root.queue.push([fn, args || []]);
        flush.restart();
    }

    Timer {
        id: flush
        interval: 0
        onTriggered: {
            var q = root.queue;
            root.queue = [];
            for (var i = 0; i < q.length; i++) {
                var fn = q[i][0], args = q[i][1], h = root.handler;
                if (h && typeof h[fn] === "function") {
                    h[fn].apply(h, args);
                } else {
                    Quickshell.execDetached(["qs", "-p", Quickshell.env("HOME") + "/.config/quickshell/dynamique-island",
                        "ipc", "call", "dynamique-island", fn].concat(args.map(function (a) { return String(a); })));
                }
            }
        }
    }
}
