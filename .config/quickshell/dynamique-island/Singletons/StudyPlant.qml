pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io

/**
 * Plante de révision (22/12/2026) : petite plante dans l'île (components/PlantGlyph.qml, à gauche de l'heure) qui pousse avec
 * le temps passé en mode cours (Cours.active), une minute à la fois. Stades : 0 graine, 1 pousse (30 min), 2 jeune plante
 * (2 h), 3 plante (5 h), 4 en fleur (10 h). Après 3 jours sans mode cours elle fane, et perd 15 % de son temps par jour de plus,
 * jusqu'à la prochaine révision (qui la redresse aussitôt).
 * État : ~/.local/state/dynamique-island/plante.json {minutes, lastStudy, lastDecay, today, todayMin}.
 * Interrupteur : Flags.studyPlant (Réglages › Apparence). Essai : `ipc call dynamique-island plant <minutes>|fane|reset`.
 */
Singleton {
    id: root

    readonly property bool ready: true

    property real minutes: 0
    property string lastStudy: ""
    property string lastDecay: ""
    property string today: root.dayOf(new Date())
    property real todayMin: 0
    /** Essai : forcer l'air fané. */
    property bool forceWilt: false

    readonly property var steps: [30, 120, 300, 600]
    readonly property int stage: root.minutes >= 600 ? 4 : (root.minutes >= 300 ? 3 : (root.minutes >= 120 ? 2 : (root.minutes >= 30 ? 1 : 0)))
    readonly property var names: ["graine", "pousse", "jeune plante", "plante", "en fleur"]
    readonly property int daysSince: root.lastStudy === "" ? 0 : root.daysBetween(root.lastStudy, root.today)
    readonly property bool wilted: root.forceWilt || (root.lastStudy !== "" && root.daysSince >= 3)
    /** Texte pour les Réglages. */
    readonly property string summary: {
        var h = Math.floor(root.minutes / 60), mn = Math.round(root.minutes % 60);
        var t = (h > 0 ? h + " h " + (mn < 10 ? "0" : "") + mn : mn + " min") + " de révision";
        var w = root.wilted ? " · fanée, à arroser (mode cours)" : (root.todayMin >= 1 ? " · arrosée aujourd'hui" : "");
        return "Stade : " + root.names[root.stage] + " · " + t + w;
    }

    function dayOf(d) { return Qt.formatDate(d, "yyyy-MM-dd"); }
    function daysBetween(a, b) {
        var da = new Date(a + "T00:00:00"), db = new Date(b + "T00:00:00");
        return Math.max(0, Math.round((db - da) / 86400000));
    }

    readonly property string path: (Quickshell.env("XDG_STATE_HOME") || (Quickshell.env("HOME") + "/.local/state")) + "/dynamique-island/plante.json"
    FileView {
        id: file
        path: root.path
        blockLoading: true
        printErrors: false
        onLoaded: root.load()
    }
    property bool loaded: false
    function load() {
        try {
            var d = JSON.parse(file.text());
            root.minutes = Number(d.minutes) || 0;
            root.lastStudy = d.lastStudy || "";
            root.lastDecay = d.lastDecay || "";
            root.todayMin = d.today === root.today ? (Number(d.todayMin) || 0) : 0;
        } catch (e) {}
        root.loaded = true;
        root.decay();
    }
    Component.onCompleted: if (!root.loaded) root.load()
    function save() {
        file.setText(JSON.stringify({ minutes: Math.round(root.minutes * 10) / 10, lastStudy: root.lastStudy, lastDecay: root.lastDecay,
            today: root.today, todayMin: root.todayMin }));
    }

    /** Une fois par jour : passé 3 jours sans révision, -15 % par jour de trop. */
    function decay() {
        if (root.lastStudy === "" || root.lastDecay === root.today) return;
        var from = root.lastDecay !== "" && root.lastDecay > root.lastStudy ? root.lastDecay : root.lastStudy;
        var late = Math.min(root.daysBetween(root.lastStudy, root.today) - 2, root.daysBetween(from, root.today));
        if (late > 0) root.minutes = root.minutes * Math.pow(0.85, late);
        root.lastDecay = root.today;
        root.save();
    }

    // Une minute en mode cours = une minute de croissance ; changement de jour : remise à zéro du compteur du jour + fanaison
    Timer {
        interval: 60000
        repeat: true
        running: root.loaded
        onTriggered: {
            var t = root.dayOf(new Date());
            if (t !== root.today) { root.today = t; root.todayMin = 0; root.decay(); }
            if (!Cours.active) return;
            root.minutes += 1;
            root.todayMin += 1;
            root.lastStudy = root.today;
            root.save();
        }
    }

    /** Essai depuis l'IPC : ajouter des minutes, « fane » (bascule l'air fané), « reset ». */
    function test(arg) {
        if (arg === "fane") { root.forceWilt = !root.forceWilt; return; }
        if (arg === "reset") { root.minutes = 0; root.lastStudy = ""; root.lastDecay = ""; root.todayMin = 0; root.forceWilt = false; root.save(); return; }
        var n = Number(arg);
        if (n) { root.minutes = Math.max(0, root.minutes + n); root.save(); }
    }
}
