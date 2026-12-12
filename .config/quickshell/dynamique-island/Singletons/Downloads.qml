pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import "../lib/format.js" as Fmt

/**
 * Téléchargements du navigateur (island-downloads.py) : la liste en cours
 * (nom, taille, débit, échec ou interruption) et le dernier terminé ou
 * échoué, gardé quelques secondes pour la
 * bulle (Ouvrir / Dossier / Jellyfin pour une vidéo / Corbeille), gelé tant
 * qu'elle est survolée.
 */
Singleton {
    id: root

    /** [{ name, bytes, bps, total, eta, paused?, failed?, stalled?,
     *     id + ctl + canPause + launch pour Firefox piloté }] */
    property var active: []
    /** { name, path, bytes } ou null */
    property var done: null
    /** Dernier échec : { name, bytes, reason } ou null (annulé, réseau...). */
    property var failed: null
    property bool hovered: false

    readonly property bool busy: active.length > 0
    readonly property bool doneIsVideo: done !== null
        && /\.(mkv|mp4|avi|m4v|mov|webm|wmv|flv|mpg|mpeg)$/i.test(done.name)

    function fmtBytes(b) { return Fmt.fmtBytes(b); }
    function fmtRate(b) { return Fmt.fmtRate(b); }

    function dismiss() { done = null; failed = null; }

    /** Téléchargements fermés à la main (croix de la bulle) : ils ne ré-ouvrent plus la bulle,
     *  même bloqués ou interrompus, tant qu'ils restent dans la liste du navigateur. Gardés dans
     *  un fichier pour survivre à un redémarrage de l'île. clé = id ou nom. */
    property var ignored: ({})
    property var rawActive: []
    /** Vrai dès que la liste du navigateur est arrivée (avant, on n'oublie aucun téléchargement fermé). */
    property bool listSeen: false
    /** Vrai une fois la liste des fermés lue : avant, aucune alerte (sinon un téléchargement déjà fermé la redéclenchait à chaque rechargement). */
    property bool ignLoaded: false
    readonly property string ignoredPath: (Quickshell.env("XDG_CACHE_HOME") || (Quickshell.env("HOME") + "/.cache")) + "/dynamique-island/downloads-ignored.json"
    FileView {
        id: ignView
        path: root.ignoredPath
        printErrors: false
        onLoaded: { try { root.ignored = JSON.parse(ignView.text()) || {}; } catch (e) {} root.ignLoaded = true; root.applyIgnored(); }
        onLoadFailed: { root.ignLoaded = true; root.applyIgnored(); }
    }
    function keyOf(d) { return d.id || d.name; }
    function saveIgnored() {
        Quickshell.execDetached(["sh", "-c", "mkdir -p \"$(dirname \"$1\")\" && printf '%s' \"$0\" > \"$1\"",
            JSON.stringify(root.ignored), root.ignoredPath]);
    }
    function applyIgnored() {
        var ig = Object.assign({}, root.ignored), present = {}, changed = false;
        if (!root.listSeen) { root.active = root.rawActive.filter(function (d) { return !root.ignored[keyOf(d)]; }); return; }
        for (var i = 0; i < root.rawActive.length; i++) present[keyOf(root.rawActive[i])] = true;
        // Un fermé est oublié seulement après 6 h d'absence de la liste (un trou passager du
        // navigateur ne doit pas le faire revenir) ; vu à nouveau, son compteur repart.
        var now = Date.now();
        for (var k in ig) {
            if (present[k]) { if (now - ig[k] > 60000) { ig[k] = now; changed = true; } }
            else if (ig[k] > 1e12 && now - ig[k] > 6 * 3600 * 1000) { delete ig[k]; changed = true; }
        }
        if (changed) { root.ignored = ig; saveIgnored(); }
        root.active = root.rawActive.filter(function (d) { return !root.ignored[keyOf(d)]; });
    }
    /** Ferme la bulle : le téléchargement en cours (s'il y en a) est masqué, sans l'arrêter. */
    function ignoreAll() {
        var ig = Object.assign({}, root.ignored);
        for (var i = 0; i < root.rawActive.length; i++) ig[keyOf(root.rawActive[i])] = Date.now();
        root.ignored = ig;
        saveIgnored();
        applyIgnored();
        dismiss();
    }

    /** Commandes vers Firefox (module firefox-island, lu toutes les 0,5 s). */
    readonly property string cmdFile: Quickshell.env("HOME") + "/.cache/dynamique-island/firefox-downloads.cmd"
    /** Pause / reprise / annulation / ouverture d'un téléchargement en cours.
     *  op = pause | resume | cancel | open | folder ; un téléchargement non
     *  pilotable (Brave, Firefox sans le module) n'a que « folder ». */
    function act(op, d) {
        if (!d) return;
        if (op === "folder") {
            var dir = d.id ? d.id.substring(0, d.id.lastIndexOf("/")) : Quickshell.env("HOME") + "/Téléchargements";
            Quickshell.execDetached(["thunar", dir]);
            return;
        }
        if (!d.ctl) return;
        Quickshell.execDetached(["sh", "-c", 'printf "%s\\t%s\\n" "$1" "$2" >> "$3"', "sh", op, d.id, root.cmdFile]);
    }
    /** Un téléchargement en cours est-il en échec ou bloqué ? */
    function problem(d) { return !!d && (!!d.failed || (d.stalled || 0) > 0); }
    function problemText(d) {
        if (!d) return "";
        if (d.failed) return "Échec · " + d.failed;
        if (d.stalled) return "Interrompu";
        return "";
    }
    function openFile() {
        if (done) Quickshell.execDetached(["xdg-open", done.path]);
        dismiss();
    }
    function openFolder() {
        if (done) Quickshell.execDetached(["thunar", done.path.substring(0, done.path.lastIndexOf("/"))]);
        dismiss();
    }
    /** Nombre de téléchargements en pause / bloqués / en échec. */
    readonly property int stuck: active.filter(function (d) { return problem(d); }).length
    /** Notification une seule fois par téléchargement qui s'interrompt :
     *  pas de nouvelle alerte s'il repart puis recoupe (connexion instable),
     *  seulement s'il a quitté la liste depuis plus de 10 min puis revient. */
    property var warned: ({})
    /** Première liste reçue : ce qui est déjà interrompu au démarrage de
     *  l'île n'est pas réannoncé (seulement les nouveaux arrêts). */
    property bool firstList: false
    function checkStalls() {
        if (!root.listSeen || !root.ignLoaded) return;
        var w = Object.assign({}, root.warned), now = {};
        if (!root.firstList) {
            root.firstList = true;
            for (var j = 0; j < root.active.length; j++)
                if (root.problem(root.active[j])) w[root.active[j].name] = Date.now();
            root.warned = w;
            return;
        }
        for (var i = 0; i < root.active.length; i++) {
            var d = root.active[i];
            now[d.name] = true;
            if (w[d.name]) w[d.name] = Date.now();   // vu à l'instant
            if (root.problem(d) && !w[d.name]) {
                w[d.name] = Date.now();
                Quickshell.execDetached(["notify-send", "-a", "Téléchargements", "-i", "folder-download-symbolic",
                    d.failed ? "Téléchargement en échec" : "Téléchargement interrompu",
                    d.name + (d.failed ? " · " + d.failed : "")]);
            }
        }
        // Oublié 10 min après avoir quitté la liste (un trou passager ne réarme pas).
        for (var k in w) if (!now[k] && Date.now() - w[k] > 600000) delete w[k];
        root.warned = w;
    }
    onActiveChanged: checkStalls()
    function trash() {
        if (done) Quickshell.execDetached(["gio", "trash", "--", done.path]);
        dismiss();
    }

    Process {
        id: proc
        running: Flags.downloadsOn
        command: [Quickshell.env("HOME") + "/.config/Scripts/system/ile/island-downloads.py"]
        stdout: SplitParser {
            onRead: function (line) {
                try {
                    var d = JSON.parse(line);
                    root.rawActive = d.active || [];
                    root.listSeen = true;
                    root.applyIgnored();
                    if (d.done) {
                        Quickshell.execDetached(["notify-send", "-a", "Téléchargements", "-i", "folder-download-symbolic",
                            "Téléchargement terminé", d.done.name + " · " + root.fmtBytes(d.done.bytes)]);
                        root.done = d.done;
                        root.failed = null;
                        hideTimer.restart();
                    }
                    if (d.failed) {
                        root.failed = d.failed;
                        hideTimer.restart();
                    }
                } catch (e) {}
            }
        }
        onExited: if (Flags.downloadsOn) restart.start()
    }
    Timer { id: restart; interval: 10000; onTriggered: if (Flags.downloadsOn) proc.running = true }
    Connections {
        target: Flags
        function onDownloadsOnChanged() {
            if (Flags.downloadsOn) { proc.running = true; return; }
            restart.stop(); proc.running = false;
            root.rawActive = []; root.active = []; root.done = null; root.failed = null;
        }
    }
    Timer {
        id: hideTimer
        interval: 9000
        onTriggered: if (root.hovered) restart(); else { root.done = null; root.failed = null; }
    }
}
