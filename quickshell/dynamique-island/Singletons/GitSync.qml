pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io

/**
 * Synchro GitHub (git-sync.sh) pour la bulle GitBubble et la fenêtre Git.
 *   état     : lu dans ~/.cache/dynamique-island/git-sync.json (écrit par le
 *              script, qu'il soit lancé d'ici ou par git-sync.timer le soir) ;
 *   fin OK   : coche verte, bulle fermée seule 10 s après (gelé au survol) ;
 *   échec    : reste affichée avec la raison jusqu'à fermeture (×).
 *   repos    : état + 10 derniers commits de chaque dépôt (fenêtre Git).
 */
Singleton {
    id: root

    readonly property string script: Quickshell.env("HOME") + "/.config/Scripts/system/sauvegarde/git-sync.sh"
    /** Dépôts de « Tout synchroniser » : le dépôt public (savpub) n'en fait jamais partie, on le publie à part. */
    readonly property var repoKeys: ["perso", "cours", "dotfiles"]
    readonly property string pubLabel: "Dotfiles publics"

    property bool running: false
    property bool ok: true
    property string repo: ""
    property string step: ""
    property string msg: ""
    property int i: 0
    property int n: 0
    /** Fin de la dernière synchro (secondes epoch, 0 si inconnue). */
    property real ts: 0
    property bool hovered: false
    /** Fin vue pendant cette session : bulle encore affichée. */
    property bool showDone: false
    readonly property bool shown: running || showDone

    /** [{ key, name, path, changes, ahead, commits: [{ h, d, s }] }] */
    property var repos: []
    property string undoMsg: ""
    /** Dernier résultat propre à chaque tuile du menu Arch, écrit par git-sync.sh : { ok, msg, ts }.
     *  dotfiles-hyprland lit lastPrive, MatxIOS lit lastPublic (avant : un seul état, partagé par les deux tuiles). */
    property var lastPrive: ({ ok: true, msg: "", ts: 0 })
    property var lastPublic: ({ ok: true, msg: "", ts: 0 })

    function sync(keys) {
        if (running || syncProc.running) return;
        syncProc.command = [root.script].concat(keys || []);
        syncProc.running = true;
    }
    function undo(key) {
        if (undoProc.running) return;
        undoProc.command = [root.script, "undo", key];
        undoProc.running = true;
    }
    function refresh() { if (!info.running) info.running = true; }

    FileView {
        id: stateFile
        path: (Quickshell.env("XDG_CACHE_HOME") || (Quickshell.env("HOME") + "/.cache")) + "/dynamique-island/git-sync.json"
        watchChanges: true
        printErrors: false
        onFileChanged: reload()
        onLoaded: {
            var o;
            try { o = JSON.parse(text()); } catch (e) { return; }
            var wasRunning = root.running;
            root.ts = o.ts || 0;
            // Au démarrage de l'île : un vieux résultat ne réapparaît pas
            if (!root.started) {
                root.started = true;
                if (!o.running) return;
            }
            root.running = o.running; root.ok = o.ok; root.repo = o.repo || "";
            root.step = o.step || ""; root.msg = o.msg || ""; root.i = o.i || 0; root.n = o.n || 0;
            if (o.running) { root.showDone = false; doneTimer.stop(); }
            else if (wasRunning) {
                root.showDone = true;
                if (root.ok) doneTimer.restart();
                root.refresh();
            }
        }
    }
    FileView {
        path: (Quickshell.env("XDG_CACHE_HOME") || (Quickshell.env("HOME") + "/.cache")) + "/dynamique-island/git-sync-prive.json"
        watchChanges: true
        printErrors: false
        onFileChanged: reload()
        onLoaded: { try { root.lastPrive = JSON.parse(text()); } catch (e) {} }
    }
    FileView {
        path: (Quickshell.env("XDG_CACHE_HOME") || (Quickshell.env("HOME") + "/.cache")) + "/dynamique-island/git-sync-public.json"
        watchChanges: true
        printErrors: false
        onFileChanged: reload()
        onLoaded: { try { root.lastPublic = JSON.parse(text()); } catch (e) {} }
    }
    property bool started: false
    Timer {
        id: doneTimer
        interval: 10000
        onTriggered: if (root.hovered) restart(); else root.showDone = false
    }

    Process { id: syncProc; onExited: root.refresh() }
    Process {
        id: undoProc
        stdout: StdioCollector { id: undoOut }
        stderr: StdioCollector { id: undoErr }
        onExited: function (code) {
            root.undoMsg = code === 0 ? "Commits annulés (fichiers gardés)" : undoErr.text.trim();
            undoMsgTimer.restart();
            root.refresh();
        }
    }
    Timer { id: undoMsgTimer; interval: 5000; onTriggered: root.undoMsg = "" }

    /** État des dépôts pour la fenêtre Git (une ligne JSON par dépôt). */
    Process {
        id: info
        command: ["bash", "-c", `
            for spec in "perso|Perso|$HOME/Documents/Perso" "cours|Cours|$HOME/Documents/Cours" "dotfiles|Dotfiles|$HOME/dotfiles" "public|Dotfiles publics|$HOME/dotfiles-public"; do
                IFS='|' read -r key name d <<< "$spec"
                [ -d "$d/.git" ] || continue
                ch=$(git -C "$d" status --porcelain -- . ':(exclude).claude' ':(exclude).obsidian/workspace.json' ':(exclude).obsidian/workspace-mobile.json' 2>/dev/null | wc -l)
                ah=$(git -C "$d" rev-list --count '@{u}..HEAD' 2>/dev/null || echo 0)
                git -C "$d" log -10 --format='%h%x1f%cr%x1f%s' 2>/dev/null \\
                  | jq -R -s -c --arg key "$key" --arg name "$name" --arg d "$d" --argjson ch "$ch" --argjson ah "$ah" \\
                    '{key:$key, name:$name, path:$d, changes:$ch, ahead:$ah,
                      commits:[split("\\n")[] | select(length>0) | split("\\u001f") | {h:.[0], d:.[1], s:.[2]}]}'
            done | jq -s -c '.'
        `]
        stdout: StdioCollector {
            onStreamFinished: { try { root.repos = JSON.parse(this.text); } catch (e) {} }
        }
    }
}
