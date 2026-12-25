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

    property real lastRefresh: 0
    function refresh() { if (!countProc.running) { root.lastRefresh = Date.now(); countProc.running = true; } }
    /** Ouverture du dock (24/12/2026) : relit seulement si la dernière lecture date de plus de `ms` (ouvertures répétées). */
    function refreshIfStale(ms) { if (Date.now() - root.lastRefresh >= ms) root.refresh(); }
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
    // Relevé de fond toutes les 60 s (8 s avant le 23/12/2026 : ~20 processus par minute pour rien) ; le dock relit
    // l'état à chaque ouverture (BottomDock onOpenChanged) et après une demande de phrases (askProc).
    Timer { interval: 60000; running: true; repeat: true; triggeredOnStart: true; onTriggered: root.refresh() }
}
