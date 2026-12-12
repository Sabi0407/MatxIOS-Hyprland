pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io

/**
 * Mises à jour système pour l'île (le homelab a son singleton : Homelab) : island-update.sh fait le travail
 * (vérification, pacman / AUR / Flatpak via pkexec) et publie son état dans
 * island-update.json ; ce singleton le lit (FileView + watchChanges), comme
 * BackupUsb. La vérification périodique et la notification "mises à jour
 * disponibles" viennent de island-update-check.timer (systemd utilisateur).
 */
Singleton {
    id: root

    readonly property string script: Quickshell.env("HOME") + "/.config/Scripts/system/ile/island-update.sh"
    readonly property string stateDir: (Quickshell.env("XDG_STATE_HOME") || (Quickshell.env("HOME") + "/.local/state"))
    readonly property string statusFile: root.stateDir + "/island-update.json"
    readonly property string logFile: root.stateDir + "/island-update.log"

    property string state: "idle"
    property string step: ""
    /** Fenêtre « Mises à jour en direct » (centrée) : ouverte ou non, onglet (« pc » | « homelab ») et filtre (étape ou serveur). */
    property bool liveOpen: false
    property string liveTab: "pc"
    property string liveFilter: ""
    function openLive(tab, filter) { liveTab = tab === "homelab" ? "homelab" : "pc"; liveFilter = filter || ""; liveOpen = true; }
    /** Nom d'une étape tel qu'affiché dans l'île : l'étape « Système » (pacman) s'appelle « MAJ ». Le script garde ses noms internes. */
    function label(name) { return name === "Système" ? "MAJ" : name; }
    readonly property string stepLabel: label(step)
    property string line: ""
    property int done: 0
    property int total: 0
    property var ok: null
    property string summary: ""
    property bool reboot: false
    property var repo: []
    property var aur: []
    property var flatpak: []
    /** Étapes de la mise à jour en cours / dernière : [{ name, state }],
     *  state = pending | running | done | warn | failed | skip. */
    property var steps: []
    /** Espace disque libéré par la dernière mise à jour ("1,2 Go"). */
    property string freed: ""
    property string checkedTs: ""
    property string runTs: ""

    readonly property bool running: state === "running"
    readonly property bool checking: state === "checking"
    readonly property bool busy: state !== "idle"
    readonly property int count: repo.length + aur.length + flatpak.length
    /** Jamais vérifié : on ne sait pas encore s'il y a des mises à jour. */
    readonly property bool known: checkedTs.length > 0

    function check() {
        if (!root.busy)
            Quickshell.execDetached([root.script, "check"]);
    }
    /** « Mettre à jour » cliqué pendant la vérification (ouvrir le menu en lance une) : la mise à jour part dès qu'elle est finie, au lieu d'être ignorée sans rien dire. */
    property bool runQueued: false
    function run() {
        if (root.running) return;
        if (root.checking) { root.runQueued = true; return; }
        if (!root.busy)
            Quickshell.execDetached([root.script, "run"]);
    }
    onStateChanged: {
        if (!root.runQueued || root.state === "checking") return;
        root.runQueued = false;
        if (root.state === "idle") Quickshell.execDetached([root.script, "run"]);
    }
    /** Vérifie si la dernière vérification date de plus de `minutes`. */
    function checkIfStale(minutes) {
        var t = root.checkedTs ? new Date(root.checkedTs).getTime() : 0;
        if (Date.now() - t > minutes * 60000)
            root.check();
    }

    /** Nettoyage à la demande (island-update.sh clean) : orphelins, cache pacman (3 versions), Flatpak, fichiers temporaires de Brave. */
    property bool cleaning: cleaner.running
    property string cleanMsg: ""
    property bool cleanOk: true
    function clean() {
        if (root.busy || cleaner.running) return;
        root.cleanMsg = "";
        cleaner.running = true;
    }
    Process {
        id: cleaner
        command: [root.script, "clean"]
        stdout: StdioCollector {
            onStreamFinished: {
                try { var r = JSON.parse(this.text.trim().split("\n").pop()); root.cleanOk = r.ok; root.cleanMsg = r.msg || ""; }
                catch (e) { root.cleanOk = false; root.cleanMsg = "Nettoyage interrompu"; }
            }
        }
    }

    function reload() {
        try {
            var d = JSON.parse(file.text());
            root.state = d.state || "idle";
            root.step = d.step || "";
            root.line = d.line || "";
            root.done = d.done || 0;
            root.total = d.total || 0;
            root.ok = d.ok === undefined ? null : d.ok;
            root.summary = d.summary || "";
            root.reboot = !!d.reboot;
            root.repo = d.repo || [];
            root.aur = d.aur || [];
            root.flatpak = d.flatpak || [];
            root.steps = d.steps || [];
            root.freed = d.freed || "";
            root.checkedTs = d.checkedTs || "";
            root.runTs = d.runTs || "";
        } catch (e) {}
    }

    Component.onCompleted: {
        // Le fichier doit exister pour être surveillé ; créé vide sinon.
        Quickshell.execDetached(["sh", "-c", "[ -s \"$0\" ] || echo '{}' > \"$0\"", root.statusFile]);
    }

    FileView {
        id: file
        path: root.statusFile
        blockLoading: true
        watchChanges: true
        printErrors: false
        onLoaded: root.reload()
        onFileChanged: file.reload()
    }
}
