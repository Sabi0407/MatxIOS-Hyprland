pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import "../lib/format.js" as Fmt

/**
 * Renommage de séries pour la fenêtre « Renommer une série » (glisser un dossier dessus, Thunar → Renommer la série,
 * ou ipc renameSeries). Le moteur est serie-rename.py (JSON) :
 *   plan   dossiers → liste {path, new, kind, state} (aperçu, rien n'est touché)
 *   apply  renomme les fichiers puis les dossiers (jamais d'écrasement)
 *   undo   remet les anciens noms
 * « South.Park.S13E09.MULTi…TARDiS.mkv » → « South Park S13E09.mkv », dossier de saison → « Season 13 ».
 */
Singleton {
    id: root

    readonly property string script: Quickshell.env("HOME") + "/.config/Scripts/media/serie-rename.py"

    /** Dossiers déposés (chemins). */
    property var folders: []
    /** [{ path, new, kind: "fichier"|"dossier"|"série", state: "ok"|"existe" }] */
    property var plan: []
    /** Derniers renommages [[nouveau, ancien]] pour « Annuler ». */
    property var done: []
    property bool busy: false
    property bool planned: false
    property string message: ""
    property string error: ""

    readonly property int todo: plan.filter(function (i) { return i.state === "ok"; }).length

    function localPath(url) { return Fmt.localPath(url); }

    /** Ajoute des dossiers (chemins ou URL file://) et recalcule l'aperçu. */
    function add(list) {
        var f = root.folders.slice();
        for (var i = 0; i < list.length; i++) {
            var p = root.localPath(list[i]);
            if (p.length && f.indexOf(p) < 0) f.push(p);
        }
        root.folders = f;
        root.message = "";
        root.refresh();
    }

    function clear() {
        if (root.busy) return;
        root.folders = []; root.plan = []; root.done = [];
        root.planned = false; root.message = ""; root.error = "";
    }

    function refresh() {
        if (root.folders.length === 0) { root.plan = []; root.planned = false; return; }
        planProc.command = ["python3", "-I", root.script, "plan"].concat(root.folders);
        planProc.out = "";
        root.busy = true;
        planProc.running = true;
    }

    function apply() {
        if (root.busy || root.todo === 0) return;
        var items = root.plan.filter(function (i) { return i.state === "ok"; });
        applyProc.command = ["python3", "-I", root.script, "apply", JSON.stringify(items)];
        applyProc.out = "";
        root.busy = true;
        applyProc.running = true;
    }

    function undo() {
        if (root.busy || root.done.length === 0) return;
        undoProc.command = ["python3", "-I", root.script, "undo", JSON.stringify(root.done)];
        undoProc.out = "";
        root.busy = true;
        undoProc.running = true;
    }

    Process {
        id: planProc
        property string out: ""
        stdout: StdioCollector { onStreamFinished: planProc.out = this.text }
        onExited: {
            root.busy = false;
            try { root.plan = JSON.parse(planProc.out); root.error = ""; }
            catch (e) { root.plan = []; root.error = "Lecture du dossier impossible"; }
            root.planned = true;
        }
    }

    Process {
        id: applyProc
        property string out: ""
        stdout: StdioCollector { onStreamFinished: applyProc.out = this.text }
        onExited: {
            root.busy = false;
            var r = null;
            try { r = JSON.parse(applyProc.out); } catch (e) { root.error = "Renommage interrompu"; return; }
            root.done = r.done;
            root.error = r.errors.length ? r.errors.slice(0, 3).join(" ; ") : "";
            root.message = r.done.length + " élément" + (r.done.length > 1 ? "s" : "") + " renommé" + (r.done.length > 1 ? "s" : "");
            // Les dossiers déposés ont pu changer de nom (« South.Park.COMPLETE » → « South Park »).
            var mv = r.moved || {};
            root.folders = root.folders.map(function (f) { return mv[f] !== undefined ? mv[f] : f; });
            root.refresh();
        }
    }

    Process {
        id: undoProc
        property string out: ""
        stdout: StdioCollector { onStreamFinished: undoProc.out = this.text }
        onExited: {
            root.busy = false;
            var r = null;
            try { r = JSON.parse(undoProc.out); } catch (e) { return; }
            var bk = r.back || {};
            root.folders = root.folders.map(function (f) { return bk[f] !== undefined ? bk[f] : f; });
            root.done = [];
            root.message = "Anciens noms rétablis";
            root.refresh();
        }
    }
}
