pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import "../lib/format.js" as Fmt

/**
 * Archivage de photos / vidéos (archive.sh) pour la fenêtre « Archiver »
 * (Mod+Alt+A, ou clic droit Thunar → Archiver…). Une liste, un format, une sortie, une progression.
 *   formats : tar · tar.zst · zip · 7z — sans recompression (tar.zst léger),
 *   empreinte SHA-256 en option (ARCHIVE.sha256 à côté),
 *   mot de passe pour 7z seulement, passé à archive.sh par l'entrée
 *   standard (jamais en argument) puis oublié.
 *
 * Mode Extraire : quand la liste ne contient que des archives (zip, 7z,
 * rar, tar…), le même bouton les extrait (archive.sh extract) — à côté de
 * chaque archive ou dans la destination choisie, sans dossier en double.
 * Archive protégée : le champ mot de passe apparaît après le premier essai.
 */
Singleton {
    id: root

    readonly property string script: Quickshell.env("HOME") + "/.config/Scripts/system/fichiers/archive.sh"

    /** [{ path, name, size, files, dir, probing }] */
    property var items: []
    property string format: "tar"
    property bool checksum: true
    property string password: ""
    /** Dossier de sortie : "" = celui du 1er élément. */
    property string outDirCustom: ""
    property string customName: ""

    property bool running: false
    property int pct: 0
    property int eta: -1
    property real speed: 0
    property string phase: ""
    property string error: ""
    property string lastOut: ""
    property string lastSha: ""
    /** Archive créée sans erreur (shell.qml ferme la fenêtre si Flags.archiveAutoClose). */
    signal succeeded()

    readonly property var formats: [
        { value: "tar", label: "TAR", ext: ".tar", desc: "Le plus rapide, idéal sous Linux · aucune compression" },
        { value: "tar.zst", label: "TAR.ZST", ext: ".tar.zst", desc: "Compression légère zstd · utile s'il y a aussi des documents" },
        { value: "zip", label: "ZIP", ext: ".zip", desc: "Lisible partout (Windows, Mac, téléphone) · sans compression" },
        { value: "7z", label: "7Z", ext: ".7z", desc: "Mot de passe possible (AES-256, noms cachés) · sans compression" }
    ]
    readonly property var fmt: formats.filter(function (f) { return f.value === root.format; })[0] || formats[0]

    readonly property var archiveRe: /\.(zip|7z|rar|tar|tgz|txz|tbz2|tzst|gz|xz|zst|bz2|cbz|cbr)$/i
    /** Que des archives dans la liste → on extrait au lieu d'archiver. */
    readonly property bool extractMode: items.length > 0 && items.every(function (f) { return !f.dir && root.archiveRe.test(f.name); })
    /** L'extraction a échoué faute de (bon) mot de passe : le champ s'affiche. */
    property bool needPassword: false
    onExtractModeChanged: root.needPassword = false
    property int lastCount: 0
    /** Dernière opération = extraction (message « Extrait » de la fenêtre). */
    property bool lastExtract: false
    property string currentName: ""
    /** Extraction suspendue (archive.sh : SIGUSR1 pause, SIGUSR2 reprise). */
    property bool paused: false

    readonly property real totalSize: items.reduce(function (a, f) { return a + (f.size || 0); }, 0)
    readonly property int totalFiles: items.reduce(function (a, f) { return a + (f.files || 0); }, 0)
    readonly property bool probingAny: items.some(function (f) { return f.probing; })
    readonly property bool canStart: items.length > 0 && !running && !probingAny

    readonly property string outDir: {
        if (root.outDirCustom.length) return root.outDirCustom;
        if (root.extractMode && root.items.length > 1) return "";
        if (!root.items.length) return Quickshell.env("HOME");
        var p = root.items[0].path;
        return p.substring(0, p.lastIndexOf("/")) || "/";
    }
    /** Nom proposé : celui de l'élément seul (sans extension), sinon
     *  « Archive <dossier> ». */
    readonly property string defaultName: {
        if (!root.items.length) return "";
        var f = root.items[0];
        if (root.items.length === 1) return f.dir ? f.name : f.name.replace(/\.[^./]+$/, "");
        var d = root.outDir;
        return "Archive " + (d.substring(d.lastIndexOf("/") + 1) || "fichiers");
    }
    readonly property string outPath: {
        if (!root.items.length) return "";
        var n = root.customName.trim().replace(/[\/\x00]/g, "-");
        return root.outDir + "/" + (n.length ? n : root.defaultName) + root.fmt.ext;
    }
    onItemsChanged: if (!root.items.length) root.customName = ""

    function fmtSize(b) {
        if (b >= 1e12) return (b / 1e12).toFixed(2).replace(".", ",") + " To";
        if (b >= 1e9) return (b / 1e9).toFixed(2).replace(".", ",") + " Go";
        if (b >= 1e6) return Math.round(b / 1e6) + " Mo";
        return Math.max(1, Math.round(b / 1e3)) + " Ko";
    }
    function fmtDur(sec) { return Fmt.fmtDur(sec); }
    function localPath(url) { return Fmt.localPath(url); }

    /** Ajoute fichiers ou dossiers (chemins ou URL file://), sans doublon. */
    function add(list) {
        var paths = [];
        for (var i = 0; i < list.length; i++) {
            var p = root.localPath(list[i]);
            if (p.length && !root.items.some(function (f) { return f.path === p; }) && paths.indexOf(p) < 0)
                paths.push(p);
        }
        if (!paths.length) return;
        root.error = ""; root.lastOut = ""; root.lastSha = "";
        var it = root.items.slice();
        for (var j = 0; j < paths.length; j++)
            it.push({ path: paths[j], name: paths[j].substring(paths[j].lastIndexOf("/") + 1), size: 0, files: 0, dir: false, probing: true });
        root.items = it;
        sizer.queue = sizer.queue.concat(paths);
        if (!sizer.running) sizer.next();
    }
    function remove(i) { var f = root.items.slice(); f.splice(i, 1); root.items = f; }
    function clear() { if (!root.running) { root.items = []; root.error = ""; root.lastOut = ""; root.lastSha = ""; } }

    function start() {
        if (!root.canStart) return;
        root.error = ""; root.lastOut = ""; root.lastSha = "";
        root.pct = 0; root.eta = -1; root.speed = 0; root.phase = "write";
        root.lastExtract = root.extractMode;
        if (root.extractMode) {
            var epw = root.password.length > 0;
            maker.command = ["bash", root.script, "extract", root.outDirCustom, epw ? "1" : "0"]
                .concat(root.items.map(function (f) { return f.path; }));
            maker.pendingPw = epw ? root.password : "";
            maker.srcs = root.items.map(function (f) { return f.path; });
            maker.trash = Flags.archiveTrashSources;
            maker.extracting = true;
            root.phase = "extract";
            root.running = true;
            maker.running = true;
            return;
        }
        maker.extracting = false;
        var pw = root.format === "7z" && root.password.length > 0;
        maker.command = ["bash", root.script, "make", root.format, root.outPath, root.checksum ? "1" : "0", pw ? "1" : "0"]
            .concat(root.items.map(function (f) { return f.path; }));
        maker.pendingPw = pw ? root.password : "";
        maker.srcs = root.items.map(function (f) { return f.path; });
        maker.trash = Flags.archiveTrashSources;
        maker.fmtUsed = root.format;
        // Mot de passe gardé en mémoire le temps de la relecture seulement (jamais écrit ni passé en argument).
        maker.testPw = pw && maker.trash ? root.password : "";
        root.running = true;
        maker.running = true;
    }
    /** Originaux à la corbeille (22/12/2026) : archive relue d'abord (archive.sh trash-checked), rien n'est touché sinon. */
    function trashSources(fmt, arc, pw, srcs) {
        if (!srcs.length) return;
        trasher.pw = pw;
        trasher.command = ["bash", root.script, "trash-checked", fmt, arc, pw.length ? "1" : "0"].concat(srcs);
        trasher.running = true;
    }
    Process {
        id: trasher
        property string pw: ""
        stdinEnabled: true
        onStarted: { if (pw.length) write(pw + "\n"); pw = ""; }
        stdout: StdioCollector {
            onStreamFinished: {
                var r;
                try { r = JSON.parse(this.text.trim().split("\n").pop()); } catch (e) { return; }
                if (r.error) Quickshell.execDetached(["notify-send", "-a", "Archives", "-i", "dialog-warning-symbolic", "Originaux gardés", r.error]);
                else Quickshell.execDetached(["notify-send", "-a", "Archives", "-i", "user-trash-symbolic", "Originaux à la corbeille",
                    r.trashed + (r.trashed > 1 ? " éléments" : " élément") + (r.trashed < r.total ? " sur " + r.total : "") + " · récupérables depuis la corbeille"]);
            }
        }
    }
    function cancel() { if (maker.running) maker.signal(15); }
    /** Pause / reprise : extraction seulement (l'archivage reste continu). */
    function togglePause() {
        if (!maker.running || !maker.extracting) return;
        maker.signal(root.paused ? 12 : 10);
        root.paused = !root.paused;
    }
    function show(path) { if (path && path.length) Quickshell.execDetached(["bash", root.script, "show", path]); }

    /** Taille de chaque élément, un à la fois (du -sb). */
    Process {
        id: sizer
        property var queue: []
        function next() {
            if (!queue.length) return;
            command = ["bash", root.script, "size", queue[0]];
            queue = queue.slice(1);
            running = true;
        }
        stdout: SplitParser {
            onRead: function (line) {
                try {
                    var r = JSON.parse(line), f = root.items.slice();
                    for (var i = 0; i < f.length; i++)
                        if (f[i].path === r.path)
                            f[i] = { path: r.path, name: f[i].name, size: r.size, files: r.files, dir: r.dir, probing: false };
                    root.items = f;
                } catch (e) {}
            }
        }
        onExited: next()
    }

    Process {
        id: maker
        property string pendingPw: ""
        property bool extracting: false
        property var srcs: []
        property bool trash: false
        property string fmtUsed: ""
        property string testPw: ""
        stdinEnabled: true
        onStarted: {
            // Mot de passe : une ligne sur l'entrée standard, puis oublié.
            if (pendingPw.length) write(pendingPw + "\n");
            pendingPw = "";
            root.password = "";
        }
        stdout: SplitParser {
            onRead: function (line) {
                var r;
                try { r = JSON.parse(line); } catch (e) { return; }
                if (r.pct !== undefined) { root.pct = r.pct; root.eta = r.eta; root.speed = r.speed; root.phase = r.phase || ""; root.currentName = r.name || ""; root.paused = r.paused === true; }
                if (r.done) { root.pct = 100; root.lastOut = r.out; root.lastSha = r.sha || ""; root.lastCount = r.count || 0; }
                if (r.error) { root.error = r.error; if (r.password) root.needPassword = true; }
                // Archive déjà extraite : elle sort de la liste (un nouvel essai,
                // après un mot de passe, ne la refait pas).
                if (r.extracted) root.items = root.items.filter(function (f) { return f.path !== r.extracted; });
            }
        }
        onExited: function (code) {
            root.running = false;
            root.paused = false;
            // Mot de passe de relecture : effacé quoi qu'il arrive (succès, échec ou annulation).
            var testPw = maker.testPw;
            maker.testPw = "";
            if (maker.extracting) {
                if (code === 0) {
                    root.items = [];
                    root.needPassword = false;
                    // Extraction réussie : les archives d'origine peuvent partir à la corbeille (pas de relecture à faire).
                    if (maker.trash) root.trashSources("none", "", "", maker.srcs);
                    root.succeeded();
                    Quickshell.execDetached(["sh", "-c",
                        'a="$(notify-send -a Archives -i package-x-generic-symbolic -A show="Afficher dans le dossier" "Extraction terminée" "$1")"; [ "$a" = show ] && bash "$2" show "$3"',
                        "sh", root.lastCount > 1 ? root.lastCount + " archives extraites" : root.lastOut.substring(root.lastOut.lastIndexOf("/") + 1),
                        root.script, root.lastOut]);
                } else if (code !== 130 && root.error.length && !root.needPassword) {
                    Quickshell.execDetached(["notify-send", "-a", "Archives", "-i", "dialog-warning-symbolic", "Extraction échouée", root.error]);
                }
                return;
            }
            if (code === 0 && root.lastOut.length) {
                root.items = [];
                if (maker.trash) root.trashSources(maker.fmtUsed, root.lastOut, testPw, maker.srcs);
                root.succeeded();
                Quickshell.execDetached(["sh", "-c",
                    'a="$(notify-send -a Archives -i package-x-generic-symbolic -A show="Afficher dans le dossier" "Archive créée" "$1")"; [ "$a" = show ] && bash "$2" show "$3"',
                    "sh", root.lastOut.substring(root.lastOut.lastIndexOf("/") + 1), root.script, root.lastOut]);
            } else if (code !== 130 && root.error.length) {
                Quickshell.execDetached(["notify-send", "-a", "Archives", "-i", "dialog-warning-symbolic", "Archivage échoué", root.error]);
            }
        }
    }
}
