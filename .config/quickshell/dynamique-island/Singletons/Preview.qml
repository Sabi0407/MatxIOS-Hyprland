pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io

/**
 * Modes aperçu (Réglages) :
 *  - lockOpen : aperçu PLEIN ÉCRAN de l'écran de verrouillage (aucun verrouillage : une fenêtre se ferme au clic, à Échap ou après 12 s) ;
 *  - tryFace(face) : essaie un style de l'île (dynamicv2 / minimal / stripmin) pendant 8 s sur la vraie île, puis revient au style d'avant.
 *    Le style d'avant est gardé dans un fichier : si l'île redémarre pendant l'essai, il est remis au démarrage.
 */
Singleton {
    id: root

    property bool lockOpen: false
    function openLock() { root.lockOpen = true; closeTimer.restart(); }
    function closeLock() { root.lockOpen = false; closeTimer.stop(); }
    Timer { id: closeTimer; interval: 12000; onTriggered: root.lockOpen = false }

    // ── Essai d'un style de l'île ──
    property string trying: ""
    property string prevFace: ""
    readonly property string trialFile: (Quickshell.env("XDG_STATE_HOME") || (Quickshell.env("HOME") + "/.local/state")) + "/dynamique-island/face-trial-prev"
    Process { id: writer }
    function tryFace(face) {
        if (root.trying === "") {
            root.prevFace = Flags.mainDisplay;
            writer.command = ["sh", "-c", "printf '%s' \"$1\" > \"$2\"", "sh", root.prevFace, root.trialFile];
            writer.running = true;
        }
        root.trying = face;
        Flags.mainDisplay = face;
        revertTimer.restart();
    }
    function revert() {
        if (root.trying === "") return;
        // Si le style a été changé entre-temps (clic sur une tuile), on ne touche à rien.
        if (Flags.mainDisplay === root.trying) Flags.mainDisplay = root.prevFace;
        root.trying = "";
        writer.command = ["rm", "-f", root.trialFile];
        writer.running = true;
    }
    Timer { id: revertTimer; interval: 8000; onTriggered: root.revert() }

    // Redémarrage de l'île pendant un essai : on remet le style d'avant.
    FileView {
        id: leftover
        path: root.trialFile
        blockLoading: true
        printErrors: false
        Component.onCompleted: {
            var t = (text() || "").trim();
            if (t === "dynamicv2" || t === "minimal" || t === "stripmin") {
                Flags.mainDisplay = t;
                writer.command = ["rm", "-f", root.trialFile];
                writer.running = true;
            }
        }
    }
}
