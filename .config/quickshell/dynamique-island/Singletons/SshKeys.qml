pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io

/**
 * Clés SSH du homelab (admin, vpn) : combien manquent dans l'agent de la session. Le bouton « clé » du dock s'en sert :
 * un clic ouvre la carte de l'île pour taper les phrases (ssh-unlock.sh ask), utile après « Plus tard » à l'ouverture de session.
 * Aucune phrase ne passe ici : le script les demande lui-même dans la carte.
 */
Singleton {
    id: root

    readonly property string script: Quickshell.env("HOME") + "/.config/Scripts/system/homelab/ssh-unlock.sh"
    property int missing: 0
    property bool asking: askProc.running
    readonly property bool allLoaded: missing === 0

    function refresh() { if (!countProc.running) countProc.running = true; }
    function ask() { if (!askProc.running) askProc.running = true; }

    Process {
        id: countProc
        command: [root.script, "missing"]
        stdout: StdioCollector { onStreamFinished: root.missing = parseInt(this.text.trim()) || 0 }
    }
    Process {
        id: askProc
        command: [root.script, "ask"]
        onExited: root.refresh()
    }
    Timer { interval: 8000; running: true; repeat: true; triggeredOnStart: true; onTriggered: root.refresh() }
}
