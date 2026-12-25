pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io

/**
 * Mode cours : en mode cours, seuls les profils « Cours » de Brave et de Firefox sont accessibles (les profils perso sont
 * verrouillés par root). Activer ne demande rien ; en sortir demande le mot de passe de la session (pkexec → agent de l'île).
 * L'état vit dans /var/lib/cours/state (écrit par root) ; tout le travail est fait par ~/.config/Scripts/system/cours/cours.sh.
 *  - installed : l'aide root est installée (sudo bash …/cours/root/install-root.sh).
 *  - active    : mode cours en cours.
 *  - busy      : bascule en cours (fenêtre de mot de passe ouverte comprise).
 *  - Île en mode cours : Ne pas déranger (emprunté via DndHold) et mouvement réduit.
 *    Le son de la sortie audio est coupé (wpctl) ; à la sortie, les réglages d'avant sont rendus (muet compris). Les valeurs
 *    d'avant sont gardées dans ~/.local/state/cours/island-prev.json pour survivre à un redémarrage de l'île.
 * IPC : qs ipc call cours toggle | on | off
 */
Singleton {
    id: root

    readonly property string script: Quickshell.env("HOME") + "/.config/Scripts/system/cours/cours.sh"
    property string raw: ""
    readonly property bool installed: raw === "on" || raw === "off"
    readonly property bool active: raw === "on"
    readonly property bool busy: proc.running

    function reload() { file.reload(); }
    function run(what) { if (proc.running) return; proc.command = [root.script, what]; proc.running = true; }
    function toggle() { root.run("toggle"); }

    FileView {
        id: file
        path: "/var/lib/cours/state"
        blockLoading: true
        printErrors: false
        onLoaded: root.raw = file.text().trim()
        onLoadFailed: root.raw = ""
    }
    // root remplace le fichier par renommage : la surveillance ne le voit pas. Les bascules passent toutes par l'île (dock, IPC
    // « cours »), qui relit l'état dès que cours.sh rend la main (proc ci-dessous) ; relecture de secours toutes les 60 s
    // (24/12/2026 ; avant : toutes les 3 s).
    Timer { interval: 60000; running: true; repeat: true; onTriggered: file.reload() }

    Process {
        id: proc
        onRunningChanged: if (!running) root.reload()
    }

    // --- Ne pas déranger + mouvement réduit pendant le mode cours -------------------------------------------------
    readonly property string prevPath: Quickshell.env("HOME") + "/.local/state/cours/island-prev.json"
    /** Dernier état connu (« on » / « off ») ; un fichier d'état illisible un instant (root le renomme) ne compte pas. */
    property string seen: ""
    property bool motionPrev: false

    FileView { id: prevFile; path: root.prevPath; blockLoading: true; printErrors: false }
    Process { id: prevWriter }

    // Son coupé pendant le mode : la sortie audio par défaut est mise en sourdine ; l'état d'avant (muet ou non) est gardé dans
    // ~/.local/state/cours/audio-prev pour survivre à un redémarrage de l'île, et rendu à la sortie (jamais « dé-muet » si elle l'était déjà).
    readonly property string audioPrev: Quickshell.env("HOME") + "/.local/state/cours/audio-prev"
    Process { id: audioProc }
    function muteAudio() {
        audioProc.command = ["sh", "-c",
            "f=\"$1\"; mkdir -p \"$(dirname \"$f\")\"; "
            + "[ -e \"$f\" ] || { if wpctl get-volume @DEFAULT_AUDIO_SINK@ | grep -q MUTED; then echo muted; else echo unmuted; fi; } > \"$f\"; "
            + "wpctl set-mute @DEFAULT_AUDIO_SINK@ 1", "sh", root.audioPrev];
        audioProc.running = true;
    }
    function restoreAudio() {
        audioProc.command = ["sh", "-c",
            "f=\"$1\"; [ -f \"$f\" ] || exit 0; "
            + "[ \"$(cat \"$f\")\" = unmuted ] && wpctl set-mute @DEFAULT_AUDIO_SINK@ 0; rm -f \"$f\"", "sh", root.audioPrev];
        audioProc.running = true;
    }

    function enter() {
        if (DndHold.holds("cours")) return;
        var saved = null;
        prevFile.reload();
        try { saved = JSON.parse(prevFile.text()); } catch (e) { saved = null; }
        DndHold.acquire("cours");
        if (saved && typeof saved.dnd === "boolean") {
            // Île redémarrée pendant le mode : le réglage persistant est déjà celui du mode, on reprend celui d'avant.
            if (DndHold.holders.length === 1) DndHold.userDnd = saved.dnd;
            root.motionPrev = !!saved.motion;
        } else {
            root.motionPrev = Flags.reduceMotion;
            prevWriter.command = ["sh", "-c", "mkdir -p \"$(dirname \"$1\")\" && printf '%s' \"$2\" > \"$1\"", "sh", root.prevPath,
                JSON.stringify({ dnd: DndHold.userDnd, motion: root.motionPrev })];
            prevWriter.running = true;
        }
        Flags.reduceMotion = true;
        root.muteAudio();
    }
    function leave() {
        var had = DndHold.holds("cours");
        DndHold.release("cours");
        if (had) {
            Flags.reduceMotion = root.motionPrev;
        } else {
            // Mode quitté pendant que l'île était arrêtée : on rend ce qui avait été mis de côté.
            prevFile.reload();
            try {
                var sv = JSON.parse(prevFile.text());
                if (typeof sv.dnd === "boolean") Flags.dnd = sv.dnd;
                if (typeof sv.motion === "boolean") Flags.reduceMotion = sv.motion;
            } catch (e) {}
        }
        prevWriter.command = ["rm", "-f", root.prevPath];
        prevWriter.running = true;
        root.restoreAudio();
    }
    onRawChanged: {
        if (raw !== "on" && raw !== "off") return;
        if (raw === root.seen) return;
        root.seen = raw;
        if (raw === "on") root.enter(); else root.leave();
    }

    IpcHandler {
        target: "cours"
        function toggle(): void { root.run("toggle"); }
        function on(): void { root.run("on"); }
        function off(): void { root.run("off"); }
    }
}
