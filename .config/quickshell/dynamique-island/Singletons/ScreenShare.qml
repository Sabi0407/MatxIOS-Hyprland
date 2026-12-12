pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Hyprland

/**
 * Partage d'écran en cours : Ne pas déranger emprunté (DndHold) et les
 * éléments sensibles de l'île (carte presse-papier, aperçu de capture,
 * consommation réseau) masqués jusqu'à la fin.
 *
 * L'évènement Hyprland `screencast` ne suffit pas : il part aussi pour
 * chaque capture (grim, écran figé de HyprQuickShot). Il sert seulement de
 * déclencheur ; le vrai critère est un flux PipeWire du portail
 * (xdg-desktop-portal-hyprland, nœud "xdph-streaming-…"), revérifié toutes
 * les 5 s tant qu'un partage est en cours.
 */
Singleton {
    id: root

    property bool active: false

    onActiveChanged: {
        if (active)
            DndHold.acquire("screenshare");
        else
            DndHold.release("screenshare");
    }

    function probe() {
        if (!proc.running)
            proc.running = true;
    }

    Process {
        id: proc
        command: ["sh", "-c", "pw-cli ls Node 2>/dev/null | grep -c 'xdph-streaming'"]
        stdout: StdioCollector {
            onStreamFinished: root.active = parseInt(this.text) > 0
        }
    }

    Connections {
        target: Hyprland
        function onRawEvent(event) {
            if (event.name === "screencast")
                settle.restart();
        }
    }
    // Le nœud PipeWire apparaît un peu après l'évènement.
    Timer { id: settle; interval: 1500; onTriggered: root.probe() }
    Timer {
        interval: 5000
        repeat: true
        running: root.active
        onTriggered: root.probe()
    }
}
