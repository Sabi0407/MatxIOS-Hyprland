pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Hyprland

/**
 * Événements de fenêtres Hyprland (remplace les démons window-events-daemon.py et scratchpad-autohide.py) : l'île écoute
 * le flux d'événements et lance ~/.config/Scripts/hypr/window-events-helper.py pour chaque action :
 *  - ouverture : retient la commande de relance (Super+Maj+T « annuler fermeture ») et sort d'un scratchpad une appli ordinaire ;
 *  - fermeture : mémorise la dernière fenêtre / le dernier scratchpad fermé ;
 *  - lien ouvert dans un navigateur déjà ouvert (urgent) : ferme le scratchpad et amène le navigateur ;
 *  - scratchpad : masqué dès que le focus le quitte ; oubliés fermés après le délai de Réglages › Scratchpad.
 */
Singleton {
    id: root

    readonly property bool ready: true
    readonly property string helper: Quickshell.env("HOME") + "/.config/Scripts/hypr/window-events-helper.py"

    function run(args) { Quickshell.execDetached(["python3", root.helper].concat(args)); }

    readonly property var focusEvents: ["activewindowv2", "activewindow", "focusedmon", "workspacev2", "activespecialv2"]

    Timer { id: hideTimer; interval: 250; onTriggered: root.run(["autohide"]) }
    Timer { interval: 60000; running: true; repeat: true; onTriggered: root.run(["reap"]) }
    Timer { interval: 2500; running: true; onTriggered: root.run(["prime"]) }

    Connections {
        target: Hyprland
        function onRawEvent(event) {
            var n = event.name, d = String(event.data || "");
            if (root.focusEvents.indexOf(n) >= 0) hideTimer.restart();
            if (n === "openwindow") {
                // adresse,espace,classe,titre
                var p = d.split(",");
                if (p.length >= 3) root.run(["opened", "0x" + p[0], p[1], p[2]]);
            } else if (n === "closewindow") {
                root.run(["closed", "0x" + d]);
            } else if (n === "urgent") {
                root.run(["urgent", "0x" + d]);
            }
        }
    }
}
