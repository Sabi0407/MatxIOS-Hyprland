pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io

/**
 * Avancement continu et temps restant des mises à jour (PC : Updates.steps ; serveurs : Homelab.progress).
 * Les scripts ne publient que l'état de chaque étape (en attente, en cours, terminé) : ce singleton mesure la durée
 * de chaque étape quand elle passe de « en cours » à « terminé », garde les 5 dernières par étape
 * (~/.local/state/dynamique-island/update-durations.json) et s'en sert pour estimer :
 *   pc / hl   { frac, remain, total, count, done, current }
 *             frac   avancement 0..1, continu (l'étape en cours compte pour sa part écoulée, jamais plus de 95 %)
 *             remain secondes restantes (étapes à venir + reste de l'étape en cours)
 * Sans historique, des durées par défaut servent d'estimation (PC : 150 s pacman, 70 s AUR, 25 s Flatpak, 45 s nettoyage ;
 * serveur : moyenne des serveurs connus, sinon 90 s). L'estimation s'affine à chaque mise à jour.
 */
Singleton {
    id: root

    /** clé (« pc:Système », « hl:Samba ») → dernières durées en secondes. */
    property var hist: ({})
    /** clé → instant (ms) où l'étape est passée « en cours ». */
    property var started: ({})
    property real now: Date.now()
    property bool ready: false

    readonly property string path: (Quickshell.env("XDG_STATE_HOME") || (Quickshell.env("HOME") + "/.local/state")) + "/dynamique-island/update-durations.json"
    readonly property var defaults: ({ "pc:Système": 150, "pc:AUR": 70, "pc:Flatpak": 25, "pc:Nettoyage": 45 })

    function avg(a) {
        if (!a || !a.length) return 0;
        var t = 0;
        for (var i = 0; i < a.length; i++) t += a[i];
        return t / a.length;
    }
    /** Durée estimée d'une étape, en secondes. */
    function est(key) {
        var a = root.hist[key];
        if (a && a.length) return Math.max(3, avg(a));
        if (root.defaults[key] !== undefined) return root.defaults[key];
        if (key.indexOf("hl:") === 0) {
            var all = [];
            for (var k in root.hist) if (k.indexOf("hl:") === 0) all.push(avg(root.hist[k]));
            return all.length ? Math.max(5, avg(all)) : 90;
        }
        return 60;
    }
    /** Secondes écoulées depuis le début de l'étape en cours (0 si elle n'est pas en cours). */
    function elapsed(key) { return root.started[key] ? Math.max(0, (root.now - root.started[key]) / 1000) : 0; }
    /** Durée de la dernière exécution terminée de l'étape (0 si inconnue). */
    function last(key) { var a = root.hist[key]; return a && a.length ? a[a.length - 1] : 0; }

    /** Avancement de l'étape (0..1) : terminée = 1, en cours = temps écoulé sur temps estimé (95 % au plus). */
    function stepFrac(kind, step) {
        var st = step.state, key = kind + ":" + step.name;
        if (st === "done" || st === "warn" || st === "failed") return 1;
        if (st === "running") return Math.min(0.95, elapsed(key) / est(key));
        return 0;
    }

    function info(kind, steps) {
        var tot = 0, doneT = 0, rem = 0, n = 0, nd = 0, cur = "";
        var list = steps || [];
        for (var i = 0; i < list.length; i++) {
            var s = list[i], st = s.state, key = kind + ":" + s.name;
            if (st === "skip" || st === "down") continue;
            var e = est(key);
            tot += e; n++;
            if (st === "done" || st === "warn" || st === "failed") { doneT += e; nd++; }
            else if (st === "running") {
                var el = elapsed(key);
                doneT += Math.min(el, e * 0.95);
                rem += Math.max(e * 0.1, e - el);
                cur = s.name;
            } else rem += e;
        }
        return { frac: tot > 0 ? Math.min(0.99, doneT / tot) : 0, remain: rem, total: tot, count: n, done: nd, current: cur };
    }

    readonly property var pc: info("pc", Updates.steps)
    readonly property var hl: info("hl", Homelab.progress || [])

    /** « moins d'1 min », « ~3 min », « ~1 h 05 » */
    function fmt(sec) {
        if (sec < 45) return "moins d'1 min";
        var m = Math.round(sec / 60);
        if (m < 60) return "~" + m + " min";
        return "~" + Math.floor(m / 60) + " h " + ("0" + (m % 60)).slice(-2);
    }
    /** Durée exacte, pour ce qui est déjà fait : « 42 s », « 1 min 12 s ». */
    function exact(sec) {
        sec = Math.round(sec);
        if (sec < 60) return sec + " s";
        return Math.floor(sec / 60) + " min " + ("0" + (sec % 60)).slice(-2) + " s";
    }
    /** Suffixe pour la pilule et les Réglages : « · ~3 min » ou "". */
    function etaText(remain) { return remain > 3 ? " · " + fmt(remain) : ""; }
    function endTime(remain) { return Qt.formatTime(new Date(root.now + remain * 1000), "HH:mm"); }

    function record(key, seconds) {
        if (seconds < 1) return;
        var h = Object.assign({}, root.hist);
        var a = (h[key] || []).slice();
        a.push(Math.round(seconds * 10) / 10);
        h[key] = a.slice(-5);
        root.hist = h;
        save();
    }
    /** Appelé à chaque changement d'état : mesure les étapes qui se terminent. */
    function track(kind, steps) {
        var st0 = Object.assign({}, root.started), changed = false;
        var list = steps || [];
        for (var i = 0; i < list.length; i++) {
            var s = list[i], key = kind + ":" + s.name, begin = st0[key];
            if (s.state === "running") {
                if (!begin) { st0[key] = Date.now(); changed = true; }
            } else if (begin) {
                if (s.state === "done" || s.state === "warn") record(key, (Date.now() - begin) / 1000);
                delete st0[key]; changed = true;
            }
        }
        if (changed) root.started = st0;
    }

    Connections { target: Updates; function onStepsChanged() { root.track("pc", Updates.steps); } }
    Connections { target: Homelab; function onProgressChanged() { root.track("hl", Homelab.progress); } }
    Timer {
        interval: 1000
        repeat: true
        running: Updates.running || Homelab.running
        onTriggered: root.now = Date.now()
    }

    function save() { if (root.ready) file.setText(JSON.stringify(root.hist)); }
    FileView {
        id: file
        path: root.path
        blockLoading: true
        atomicWrites: true
        printErrors: false
        onLoaded: { try { root.hist = JSON.parse(text()) || {}; } catch (e) {} root.ready = true; }
        onLoadFailed: root.ready = true
    }
}
