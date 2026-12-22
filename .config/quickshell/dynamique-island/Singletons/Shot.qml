pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io

/**
 * Captures d'écran de l'île (island-shot.sh). Le script publie chaque capture
 * (et chaque version annotée / floutée) dans island-shot.json ; ce singleton
 * le surveille et ouvre l'aperçu flottant sur l'écran de la capture, qui se
 * referme seul au bout de 5 s sans action (gelé tant qu'il est survolé).
 * Les actions repassent par le script : un seul endroit qui sait copier,
 * annoter, flouter ou supprimer.
 */
Singleton {
    id: root

    readonly property string script: Quickshell.env("HOME") + "/.config/Scripts/system/ile/island-shot.sh"
    readonly property string stateFile: (Quickshell.env("XDG_STATE_HOME") || (Quickshell.env("HOME") + "/.local/state")) + "/island-shot.json"

    property string path: ""
    property string mon: ""
    property string lastTs: ""
    property bool previewOpen: false
    property bool hovered: false
    /** +1 à chaque (re)démarrage du délai de fermeture : la ligne de temps de la carte repart. */
    property int tick: 0
    /** Survol : le délai de fermeture est suspendu ; à la sortie du pointeur il repart de zéro. */
    onHoveredChanged: { if (hovered) hideTimer.stop(); else if (previewOpen) arm(); }
    function arm() { hideTimer.restart(); tick += 1; }
    /** Recharge forcée de la vignette après annotation (même chemin). */
    property int rev: 0
    /** Émis juste avant que l'aperçu se ferme de lui-même ou après « Copier » : la miniature rentre dans l'encoche. */
    signal swallowed()
    /** Vrai dès que l'état présent au démarrage a été lu (sans ouvrir d'aperçu) : seules les captures
     *  suivantes ouvrent l'aperçu. Avant, un délai fixe servait de garde, mais la lecture du fichier
     *  pouvait arriver après lui (démarrage lent) : l'ancienne capture rouvrait son aperçu à chaque session. */
    property bool ready: false
    Component.onCompleted: {
        // Le fichier doit exister pour être surveillé ; créé vide sinon.
        Quickshell.execDetached(["sh", "-c", "[ -s \"$0\" ] || echo '{}' > \"$0\"", root.stateFile]);
    }

    function run(args) {
        Quickshell.execDetached([root.script].concat(args));
    }
    /** Lance le sélecteur de capture (HyprQuickShot) directement dans le mode voulu (region|window|screen|text), après un court délai,
     *  le temps que la carte qui l'a demandé disparaisse de l'écran. `delay` = minuteur en secondes (0 = tout de suite). */
    function capture(mode, delay) {
        Quickshell.execDetached(["sh", "-c", "sleep 0.35; HYPRQUICKSHOT_MODE=\"$1\" HYPRQUICKSHOT_DELAY=\"$2\" exec \"$0\"",
            Quickshell.env("HOME") + "/.config/Scripts/system/ile/hyprquickshot-launch.sh", mode, String(delay || 0)]);
    }
    /** Capture d'un écran entier (carte de choix de Mod+S), après la fermeture de la carte. */
    function screen(mon) {
        Quickshell.execDetached(["sh", "-c", "sleep 0.7; exec \"$0\" screen \"$1\"", root.script, mon]);
    }
    /** Pipette de couleur (hyprpicker) après un court délai, le temps que le lanceur disparaisse de l'écran. */
    function pick() {
        Quickshell.execDetached(["sh", "-c", "sleep 0.35; exec \"$0\" pick", root.script]);
    }
    /** Rouvre la carte de la dernière capture sur l'écran `mon` (lanceur › « Dernière capture »). Rien si aucune capture
     *  n'a encore été faite ou si le fichier a disparu (corbeille) : une notification le dit. */
    function reopen(mon) {
        if (!root.path.length) {
            Quickshell.execDetached(["notify-send", "-a", "Capture", "-t", "3000", "Aucune capture récente"]);
            return;
        }
        reopenCheck.mon = mon || root.mon;
        reopenCheck.command = ["test", "-f", root.path];
        reopenCheck.running = true;
    }
    Process {
        id: reopenCheck
        property string mon: ""
        onExited: function (exitCode) {
            if (exitCode === 0) {
                root.mon = mon;
                root.rev += 1;
                root.previewOpen = true;
                root.arm();
            } else {
                Quickshell.execDetached(["notify-send", "-a", "Capture", "-t", "3000", "La dernière capture n'existe plus"]);
            }
        }
    }
    function close() { previewOpen = false; }
    function copy() { run(["copy", path]); swallowed(); close(); }
    function annotate() { run(["annotate", path]); close(); }
    function pin() { run(["pin", path]); close(); }
    function blur() { run(["blur", path]); close(); }
    function text() { run(["text", path]); close(); }
    function remove() { run(["delete", path]); close(); }
    function open() { Quickshell.execDetached(["xdg-open", path]); close(); }

    function reload() {
        try {
            var d = JSON.parse(file.text());
            var first = !root.ready;
            if (!d.path || d.ts === root.lastTs) {
                root.ready = true;
                return;
            }
            root.lastTs = d.ts;
            root.path = d.path;
            root.mon = d.mon || "";
            root.rev += 1;
            // Pas d'aperçu pour l'état déjà présent au démarrage de l'île.
            if (!first) {
                root.previewOpen = true;
                root.arm();
            }
            root.ready = true;
        } catch (e) {}
    }

    Timer {
        id: hideTimer
        interval: Math.max(2, Flags.shotPreviewSec) * 1000
        onTriggered: { root.swallowed(); root.previewOpen = false; }
    }

    FileView {
        id: file
        path: root.stateFile
        blockLoading: true
        watchChanges: true
        printErrors: false
        onLoaded: root.reload()
        onFileChanged: { file.reload(); }
    }
}
