pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import "../lib/format.js" as Fmt

/**
 * Fusion de vidéos bout à bout (video-merge.sh) pour la page « Fusion vidéo »
 * (Réglages › Outils) : liste ordonnée, analyse (durée, format identique ?),
 * fusion avec pourcentage / temps restant / vitesse, annulation.
 * Sans réencodage quand toutes les vidéos ont le même format (quelques
 * secondes, sans perte), sinon réencodage H.264 au format de la 1re.
 * Sortie : ~/Téléchargements/Vidéo fusion/« <nom de la 1re> (fusion).<ext> »
 * (dossier recréé à chaque fusion), renommable à la fin depuis la page.
 */
Singleton {
    id: root

    readonly property string script: Quickshell.env("HOME") + "/.config/Scripts/system/outils/video-merge.sh"
    readonly property var videoExt: /\.(mp4|mkv|mov|m4v|webm|avi|ts|wmv|mpg|mpeg)$/i

    /** [{ path, name, dur, sig, ok, w, h, vcodec, acodec, size, thumb }] dans l'ordre de fusion. */
    property var files: []
    property bool running: false
    property int pct: 0
    property int eta: -1
    property real speed: 0
    property string mode: ""
    /** "final" : réécriture de l'index en fin de fusion (pas d'avancement). */
    property string phase: ""
    property string error: ""
    property string lastOut: ""

    readonly property real totalDur: files.reduce(function (a, f) { return a + (f.dur || 0); }, 0)
    readonly property bool allOk: files.length > 0 && files.every(function (f) { return f.ok; })
    readonly property bool canCopy: files.length > 1 && files.every(function (f) { return f.sig === files[0].sig; })
    /** Liste prête : se fusionne tout de suite, ou rejoint la file si une fusion tourne. */
    readonly property bool canQueue: files.length > 1 && allOk && !probing.running

    /** Fusion en cours : { out, dur, n, mode } (la liste « files » est libérée
     *  dès le départ pour préparer la suivante). */
    property var job: null
    /** File d'attente : [{ out, files: [chemins], dur, mode }], lancées l'une
     *  après l'autre ; gardée sur disque (merge-queue.json). */
    property var queue: []
    readonly property string queueFile: Quickshell.env("HOME") + "/.local/state/dynamique-island/merge-queue.json"
    function saveQueue() {
        Quickshell.execDetached(["sh", "-c", "mkdir -p \"${2%/*}\" && printf '%s' \"$1\" > \"$2\"", "sh",
            JSON.stringify(root.queue), root.queueFile]);
    }
    function unqueue(i) { var q = root.queue.slice(); q.splice(i, 1); root.queue = q; root.saveQueue(); }
    function moveQueued(i, d) {
        var j = i + d;
        if (j < 0 || j >= root.queue.length) return;
        var q = root.queue.slice(), t = q[i]; q[i] = q[j]; q[j] = t;
        root.queue = q; root.saveQueue();
    }
    Process {
        id: queueLoad
        command: ["cat", root.queueFile]
        Component.onCompleted: running = true
        property bool autoRun: false
        stdout: StdioCollector {
            onStreamFinished: {
                try { var q = JSON.parse(this.text); if (Array.isArray(q)) root.queue = q; } catch (e) {}
                if (queueLoad.autoRun) { queueLoad.autoRun = false; root.runNext(); }
            }
        }
    }
    /** Relit la file sur disque (ajoutée par un script) et la lance si rien ne tourne. */
    /** Lance la prochaine fusion de la file (rien si une fusion tourne). */
    function runNext() {
        if (root.running || !root.queue.length) return;
        var j = root.queue[0];
        root.queue = root.queue.slice(1);
        root.saveQueue();
        root.runJob(j);
    }
    Timer { id: nextTimer; interval: 2000; onTriggered: root.runNext() }
    /** Dossier de sortie (recréé par le script à chaque fusion). */
    readonly property string defaultOutDir: Quickshell.env("HOME") + "/Téléchargements/Vidéo fusion"
    /** Dossier choisi dans la fenêtre (Flags.mergeOutDir, 22/12/2026) ; sinon le dossier d'origine. */
    readonly property string outDir: Flags.mergeOutDir.length ? Flags.mergeOutDir : root.defaultOutDir
    /** Nom de sortie choisi avant la fusion ("" = nom de la 1re vidéo + « (fusion) »). */
    property string customName: ""
    readonly property string defaultName: files.length ? (root.folderTitle || root.cleanTitle(files[0].name)) : ""
    /** Toutes les vidéos d'un même dossier qui n'en contient pas d'autres
     *  (un dossier par film) : son nom sert de titre. "" sinon. */
    readonly property string folderTitle: {
        if (files.length < 2) return "";
        var dir = function (p) { return p.substring(0, p.lastIndexOf("/")); };
        var d = dir(files[0].path);
        for (var i = 0; i < files.length; i++)
            if (dir(files[i].path) !== d || files[i].probing || files[i].dircount !== files.length) return "";
        return d.substring(d.lastIndexOf("/") + 1).trim();
    }
    /**
     * Titre de sortie tiré du nom de la 1re vidéo, sans le repère de partie :
     *   « Film 5 - Scène 1 - Détail »           → « Film 5 »
     *   « A et B - Titre pt. 1 - Site »         → « A et B - Titre - Site »
     *   « Série S01E02 »                         → « Série »
     *   « Scene 1 From Film 5 - 1080p »          → « Film 5 »
     * Sans repère reconnu : nom + « (fusion) ».
     */
    function cleanTitle(name) {
        var n = String(name).replace(/\.[^.]+$/, "").replace(/\s*\n\s*/g, " ");
        var m = n.match(/^(.*?)\s+-\s+Sc[eè]ne\s+\d+(\s+-\s+.*)?$/i);
        if (m) return m[1].trim();
        m = n.match(/^Sc[eè]ne\s+\d+\s+From\s+(.*?)(?:\s+-\s+\d{3,4}p)?$/i);   // « Scene 1 From Film - 1080p »
        if (m) return m[1].trim();
        var c = n.replace(/(^|[\s._-])(?:part|partie|pt|scene|scène|sc|episode|épisode|ep|chapter|chapitre|cd|disc|disque)[\s._-]*\.?[\s._-]*0*\d{1,3}(?=$|[\s._-])/gi, "$1")
                 .replace(/(^|[\s._-])s\d{1,2}[\s._-]*e\d{1,3}(?=$|[\s._-])/gi, "$1")
                 .replace(/\s+-\s+-\s+/g, " - ").replace(/_{2,}/g, "_").replace(/\s{2,}/g, " ").replace(/\.{2,}/g, ".")
                 .replace(/^[\s._-]+|[\s._-]+$/g, "");
        return c.length && c !== n ? c : n + " (fusion)";
    }
    // Liste vidée (fusion finie, Vider, dernier ✕) : on repart d'un nom neuf.
    onFilesChanged: if (!root.files.length) root.customName = ""
    readonly property string outExt: files.length ? ((files[0].name.match(/\.[^.]+$/) || [".mp4"])[0]) : ".mp4"
    readonly property string outPath: {
        if (files.length === 0) return "";
        var n = root.customName.trim().replace(/[\/\x00]/g, "-");
        return root.outDir + "/" + (n.length ? n : root.defaultName) + root.outExt;
    }
    readonly property real totalSize: files.reduce(function (a, f) { return a + (f.size || 0); }, 0)
    function fmtSize(b) {
        if (b >= 1e9) return (b / 1e9).toFixed(2).replace(".", ",") + " Go";
        return Math.round(b / 1e6) + " Mo";
    }
    property string renameError: ""

    /** Historique des fusions réussies (video-merge.sh history), plus récent d'abord :
     *  [{ date, out, mode, dur, size, parts, exists }]. */
    property var history: []
    function refreshHistory() { if (!histProc.running) histProc.running = true; else histProc.again = true; }
    /** Retire une ligne de l'historique (le fichier n'est pas touché). */
    function forget(out) { histEdit(["history-forget", out]); }
    /** Vide tout l'historique (les vidéos ne sont pas touchées). */
    function clearHistory() { histEdit(["history-clear"]); }
    function histEdit(args) {
        histEditor.queue = histEditor.queue.concat([args]);
        if (!histEditor.running) histEditor.next();
    }
    Process {
        id: histEditor
        property var queue: []
        function next() {
            if (!queue.length) { root.refreshHistory(); return; }
            command = ["bash", root.script].concat(queue[0]);
            queue = queue.slice(1);
            running = true;
        }
        onExited: next()
    }
    function fmtDate(epoch) {
        var d = new Date(epoch * 1000), now = new Date();
        var p = function (n) { return ("0" + n).slice(-2); };
        var hm = p(d.getHours()) + ":" + p(d.getMinutes());
        if (d.toDateString() === now.toDateString()) return "Aujourd'hui " + hm;
        var y = new Date(now); y.setDate(now.getDate() - 1);
        if (d.toDateString() === y.toDateString()) return "Hier " + hm;
        return p(d.getDate()) + "/" + p(d.getMonth() + 1) + (d.getFullYear() !== now.getFullYear() ? "/" + d.getFullYear() : "") + " " + hm;
    }
    Process {
        id: histProc
        property bool again: false
        command: ["bash", root.script, "history"]
        stdout: StdioCollector {
            onStreamFinished: { try { root.history = JSON.parse(this.text); } catch (e) {} }
        }
        onExited: if (again) { again = false; running = true; }
    }
    Component.onCompleted: refreshHistory()

    /** Renomme la vidéo fusionnée (même dossier, même extension, sans écraser). */
    function rename(newName) {
        var n = String(newName).trim().replace(/[\/\x00]/g, "-");
        if (!n.length || !root.lastOut.length) return;
        var ext = (root.lastOut.match(/\.[^./]+$/) || [""])[0];
        if (ext && n.toLowerCase().endsWith(ext.toLowerCase())) n = n.slice(0, -ext.length);
        var dest = root.lastOut.substring(0, root.lastOut.lastIndexOf("/") + 1) + n + ext;
        if (dest === root.lastOut) return;
        root.renameError = "";
        renamer.dest = dest;
        renamer.command = ["sh", "-c", "[ -e \"$2\" ] && { echo 'Un fichier porte déjà ce nom' >&2; exit 1; }; mv -n -- \"$1\" \"$2\"",
            "sh", root.lastOut, dest];
        renamer.running = true;
    }
    Process {
        id: renamer
        property string dest: ""
        stderr: StdioCollector { id: renameErr }
        onExited: function (code) {
            if (code === 0) {
                root.histEdit(["history-rename", root.lastOut, renamer.dest]);
                root.lastOut = renamer.dest;
            }
            else root.renameError = renameErr.text.trim() || "Renommage impossible";
        }
    }

    /** Ouvre le dossier de la vidéo dans Thunar, vidéo sélectionnée. */
    function show(path) { if (path && path.length) Quickshell.execDetached(["bash", root.script, "show", path]); }

    function fmtDur(sec) { return Fmt.fmtDur(sec); }
    function localPath(url) {
        var s = String(url);
        if (s.indexOf("file://") === 0) s = s.substring(7);
        return decodeURIComponent(s);
    }

    /**
     * Numéro d'ordre d'une vidéo d'après son nom : S01E02, « Part 2 », « pt.2 »,
     * « Scene 3 », « Sc2 », « Episode 4 », « Chapitre 1 », « CD2 »… (-1 si aucun).
     */
    function orderNum(name) {
        var n = name.replace(/\.[^.]+$/, "");
        var m = n.match(/s(\d{1,2})[\s._-]*e(\d{1,3})/i);
        if (m) return parseInt(m[1]) * 1000 + parseInt(m[2]);
        m = n.match(/(?:^|[^a-z])(?:part|partie|pt|scene|scène|sc|episode|épisode|ep|chapter|chapitre|cd|disc|disque)[\s._-]*\.?[\s._-]*0*(\d{1,3})(?!\d)/i);
        if (m) return parseInt(m[1]);
        return -1;
    }
    /** Tri automatique : par numéro si toutes les vidéos en ont un, sinon ordre « naturel » du nom. */
    function sortFiles(list) {
        var nums = list.map(function (f) { return root.orderNum(f.name); });
        var allNum = nums.every(function (x) { return x >= 0; });
        return list.map(function (f, i) { return { f: f, n: nums[i] }; })
            .sort(function (a, b) {
                if (allNum && a.n !== b.n) return a.n - b.n;
                return a.f.name.localeCompare(b.f.name, undefined, { numeric: true, sensitivity: "base" });
            })
            .map(function (x) { return x.f; });
    }

    /** Ajoute des vidéos (chemins ou URL file://), remises dans l'ordre (sortFiles) ;
     *  les autres fichiers sont ignorés. ▲▼ restent possibles ensuite. */
    function add(list) {
        var paths = [];
        for (var i = 0; i < list.length; i++) {
            var p = root.localPath(list[i]);
            if (root.videoExt.test(p) && !root.files.some(function (f) { return f.path === p; }))
                paths.push(p);
        }
        if (!paths.length) return;
        root.error = "";
        var pending = root.files.slice();
        for (var j = 0; j < paths.length; j++)
            pending.push({ path: paths[j], name: paths[j].substring(paths[j].lastIndexOf("/") + 1), dur: 0, sig: "", ok: false, probing: true });
        root.files = root.sortFiles(pending);
        probing.queue = probing.queue.concat(paths);
        if (!probing.running) probing.next();
    }
    function remove(i) { var f = root.files.slice(); f.splice(i, 1); root.files = f; }
    /** Glisser une ligne (22/12/2026) : la vidéo `from` va à la place `to`. */
    function moveTo(from, to) {
        if (from === to || from < 0 || to < 0 || from >= root.files.length || to >= root.files.length) return;
        var f = root.files.slice(), it = f.splice(from, 1)[0];
        f.splice(to, 0, it);
        root.files = f;
    }
    function move(i, d) {
        var j = i + d;
        if (j < 0 || j >= root.files.length) return;
        var f = root.files.slice(), t = f[i]; f[i] = f[j]; f[j] = t;
        root.files = f;
    }
    function clear() { root.files = []; root.error = ""; root.customName = ""; if (!root.running) root.lastOut = ""; }

    /** Fusionne la liste ; si une fusion tourne déjà, l'ajoute à la file. */
    function start() {
        if (!root.canQueue) return;
        var j = { out: root.outPath, files: root.files.map(function (f) { return f.path; }),
                  dur: root.totalDur, mode: root.canCopy ? "copy" : "encode", trash: Flags.mergeTrashSources };
        root.files = [];
        root.customName = "";
        if (root.running) { root.queue = root.queue.concat([j]); root.saveQueue(); }
        else root.runJob(j);
    }
    function runJob(j) {
        root.error = ""; root.lastOut = ""; root.pct = 0; root.eta = -1; root.speed = 0; root.phase = "";
        root.mode = j.mode;
        root.job = { out: j.out, dur: j.dur, n: j.files.length, mode: j.mode, files: j.files, trash: j.trash === true };
        merger.command = ["bash", root.script, "merge", j.out].concat(j.files);
        root.running = true;
        merger.running = true;
    }
    function cancel() { if (merger.running) merger.signal(15); }

    /** Analyse une vidéo à la fois (durée + format). */
    Process {
        id: probing
        property var queue: []
        function next() {
            if (!queue.length) return;
            command = ["bash", root.script, "probe", queue[0]];
            queue = queue.slice(1);
            running = true;
        }
        stdout: SplitParser {
            onRead: function (line) {
                try {
                    var r = JSON.parse(line), f = root.files.slice();
                    for (var i = 0; i < f.length; i++)
                        if (f[i].path === r.path)
                            f[i] = Object.assign({ name: f[i].name, probing: false }, r);
                    root.files = f;
                } catch (e) {}
            }
        }
        onExited: next()
    }

    function readLine(line) {
        var r;
        try { r = JSON.parse(line); } catch (e) { return; }
        if (r.mode) root.mode = r.mode;
        if (r.pct !== undefined) { root.running = true; root.pct = r.pct; root.eta = r.eta; root.speed = r.speed; root.phase = r.phase || ""; }
        if (r.done) { root.pct = 100; root.lastOut = r.out; }
        if (r.error) root.error = r.error;
    }

    /** Au démarrage de l'île : reprend l'avancement d'une fusion lancée avant
     *  une relance (ffmpeg tourne encore, son script pilote a disparu). */
    Process {
        id: attacher
        command: ["bash", root.script, "attach"]
        Component.onCompleted: running = true
        stdout: SplitParser { onRead: function (line) { root.readLine(line); } }
        onExited: function (code) {
            if (code === 3) return;   // aucune fusion en cours
            root.running = false;
            if (code === 0) root.refreshHistory();
            nextTimer.restart();
        }
    }

    /** Originaux d'une fusion réussie à la corbeille (option de la fenêtre). */
    Process {
        id: trasher
        property int n: 0
        onExited: function (code) {
            Quickshell.execDetached(["notify-send", "-a", "Vidéos", "-i", code === 0 ? "user-trash-symbolic" : "dialog-warning-symbolic",
                code === 0 ? "Originaux à la corbeille" : "Originaux gardés",
                code === 0 ? (trasher.n > 1 ? trasher.n + " vidéos" : "1 vidéo") + " · récupérables depuis la corbeille"
                           : "Impossible de les mettre à la corbeille"]);
        }
    }

    Process {
        id: merger
        stdout: SplitParser { onRead: function (line) { root.readLine(line); } }
        onExited: function (code) {
            root.running = false;
            var d = root.job ? root.job.dur : 0;
            var done = root.job;
            root.job = null;
            // Suivante de la file (pas après une annulation : ▶ pour reprendre).
            if (code !== 130) nextTimer.restart();
            if (code === 0 && root.lastOut.length) {
                // Notification avec bouton « Afficher dans le dossier ».
                Quickshell.execDetached(["bash", root.script, "notify-done", root.lastOut, root.fmtDur(d)]);
                root.renameError = "";
                root.refreshHistory();
                // Originaux à la corbeille : le script a déjà vérifié que la vidéo obtenue couvre toute leur durée.
                if (done && done.trash && done.files && done.files.length) {
                    trasher.command = ["gio", "trash", "--"].concat(done.files);
                    trasher.n = done.files.length;
                    trasher.running = true;
                }
            } else if (code !== 130 && root.error.length) {
                Quickshell.execDetached(["notify-send", "-a", "Vidéos", "-i", "dialog-warning-symbolic",
                    "Fusion échouée", root.error]);
            }
        }
    }
}
