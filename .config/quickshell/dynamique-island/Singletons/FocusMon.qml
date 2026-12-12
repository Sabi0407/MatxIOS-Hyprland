pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Hyprland

/**
 * Nom de l'écran qui a le focus. Hyprland.focusedMonitor reste parfois nul (aucun évènement reçu depuis le démarrage de
 * l'île) : avec deux écrans, plus aucune île n'était « active » et les bulles de transfert, la carte YubiKey, etc.
 * disparaissaient. Ici : valeur lue une fois via hyprctl, puis suivie par les évènements focusedmon / focusedmonv2 ;
 * Hyprland.focusedMonitor reste prioritaire quand il est renseigné.
 */
Singleton {
    id: root

    property string seen: ""

    /** Faux un court instant après chaque branchement/débranchement d'écran. Les fenêtres flottantes (dock, coins) qui suivent
     *  le focus le mettent dans leur « visible » : Qt ferme la fenêtre dont l'écran vient de disparaître et ne la rouvre pas
     *  toute seule, d'où un dock absent après un débranchement du HDMI. Fermée puis rouverte sur l'écran restant, elle revient. */
    property bool settled: true
    Connections {
        target: Quickshell
        function onScreensChanged() {
            var found = false;
            for (var i = 0; i < Quickshell.screens.length; i++) if (Quickshell.screens[i].name === root.seen) found = true;
            if (!found) root.seen = "";
            root.settled = false;
            resettle.restart();
        }
    }
    Timer { id: resettle; interval: 400; onTriggered: { root.settled = true; probe.running = true; } }
    readonly property string name: (Hyprland.focusedMonitor && Hyprland.focusedMonitor.name) ? Hyprland.focusedMonitor.name : seen

    Process {
        id: probe
        command: ["sh", "-c", "hyprctl monitors -j | python3 -c \"import json,sys; print(next((m['name'] for m in json.load(sys.stdin) if m.get('focused')), ''))\""]
        stdout: StdioCollector { onStreamFinished: { var v = this.text.trim(); if (v) root.seen = v; } }
    }
    Timer { interval: 300; running: true; onTriggered: probe.running = true }

    Connections {
        target: Hyprland
        function onRawEvent(event) {
            if (event.name !== "focusedmon" && event.name !== "focusedmonv2") return;
            var d = String(event.data || ""), k = d.indexOf(",");
            var n = k >= 0 ? d.slice(0, k) : d;
            if (n) root.seen = n;
        }
    }
}
