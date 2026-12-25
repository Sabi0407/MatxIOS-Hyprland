pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import "../lib/format.js" as Fmt

/**
 * Téléchargements qBittorrent pour la bulle TorrentBubble : interroge l'API
 * Web locale (127.0.0.1:8080, sans mot de passe en local) par XMLHttpRequest,
 * sans lancer de processus : toutes les 2 s si un torrent avance, 10 s sinon (23/12/2026,
 * remplace une boucle sh + curl + jq + sleep qui lançait ~120 processus par minute).
 *   active : torrents qui téléchargent ou attendent (pas ceux finis) ;
 *   done   : dernier torrent terminé, gardé quelques secondes (coche) ;
 *   pause / reprise / ouvrir qBittorrent depuis la bulle.
 * qBittorrent fermé : liste vide, la bulle disparaît.
 */
Singleton {
    id: root

    readonly property string api: "http://127.0.0.1:8080/api/v2"
    /** [{ h, n, p, d, e, s, st }] : hash, nom, progression 0–1, débit o/s,
     *  temps restant (s), taille, état qBittorrent. */
    property var active: []
    /** Liste complète avant le masquage manuel, et torrents fermés à la main (clé = hash). */
    property var rawActive: []
    property var ignored: ({})
    /** Ferme la bulle : les torrents en cours sont masqués, sans être arrêtés. */
    function ignoreAll() {
        var ig = Object.assign({}, root.ignored);
        for (var i = 0; i < root.rawActive.length; i++) ig[root.rawActive[i].h] = Date.now();
        root.ignored = ig;
        root.active = root.rawActive.filter(function (t) { return !ig[t.h]; });
        root.done = null;
    }
    property var done: null
    property bool hovered: false
    /** Hash → progression connue au tour précédent (détecte la fin). */
    property var prev: ({})

    readonly property var running: active.filter(function (t) { return !root.isStopped(t); })
    readonly property bool busy: running.length > 0
    readonly property real totalSpeed: active.reduce(function (a, t) { return a + (t.d || 0); }, 0)

    function isStopped(t) { return /^(stopped|paused)/.test(t.st); }
    function isStalled(t) { return t.st === "stalledDL" || t.st === "metaDL"; }
    function isChecking(t) { return /^checking/.test(t.st) || t.st === "moving"; }
    function isError(t) { return t.st === "error" || t.st === "missingFiles"; }

    function fmtBytes(b) { return Fmt.fmtBytes(b); }
    function fmtRate(b) { return Fmt.fmtRate(b); }
    function fmtEta(sec) {
        if (sec < 0 || sec >= 8640000) return "";
        if (sec < 60) return "< 1 min";
        if (sec < 3600) return Math.round(sec / 60) + " min";
        if (sec < 86400) return Math.floor(sec / 3600) + " h " + ("0" + Math.round((sec % 3600) / 60)).slice(-2);
        return Math.floor(sec / 86400) + " j";
    }
    /** État lisible d'un torrent. */
    function label(t) {
        if (isError(t)) return "Erreur";
        if (isStopped(t)) return "En pause";
        if (isChecking(t)) return "Vérification";
        if (t.st === "queuedDL") return "En file";
        if (t.st === "metaDL") return "Recherche des infos…";
        if (t.st === "stalledDL") return "Aucune source";
        return "";
    }

    function toggle(t) { ctl.run(isStopped(t) ? "start" : "stop", t.h); }
    function openApp() {
        Quickshell.execDetached([Quickshell.env("HOME") + "/.config/Scripts/hypr/scratchpad-comms.sh", "toggle", "qbittorrent"]);
    }

    /** Un torrent incomplet non arrêté (téléchargement, attente, vérification) : interrogation rapide. */
    readonly property bool moving: rawActive.some(function (t) { return !root.isStopped(t); })
    /** Requête en cours : jamais deux à la fois (qBittorrent lent ou figé) ; oubliée après 8 s si elle ne finit jamais. */
    property bool pending: false
    property double pendingSince: 0

    /** Liste brute de l'API → { h, n, p, d, e, s, st }, puis tri, détection des fins, masquage manuel. */
    function apply(raw) {
        var all = [];
        for (var r = 0; r < raw.length; r++) {
            var x = raw[r];
            all.push({ h: x.hash, n: x.name, p: x.progress, d: x.dlspeed, e: x.eta, s: x.size, st: x.state });
        }
        var prev = root.prev, next = {}, act = [];
        for (var i = 0; i < all.length; i++) {
            var t = all[i];
            next[t.h] = t.p;
            // Fichiers introuvables : pas un transfert (restait à 0 % dans la pile pour toujours).
            if (t.st === "missingFiles") continue;
            if (t.p < 1 || /^checking/.test(t.st)) act.push(t);
            // Vient de finir (était incomplet au tour d'avant)
            else if (prev[t.h] !== undefined && prev[t.h] < 1) {
                root.done = { name: t.n, size: t.s };
                doneTimer.restart();
            }
        }
        root.prev = next;
        act.sort(function (a, b) { return (root.isStopped(a) - root.isStopped(b)) || (b.d - a.d); });
        // Torrents fermés à la main (croix de la bulle) : masqués tant qu'ils sont dans la liste.
        var present = {};
        for (var q = 0; q < act.length; q++) present[act[q].h] = true;
        var ig = Object.assign({}, root.ignored), changed = false;
        for (var k in ig) if (!present[k]) { delete ig[k]; changed = true; }
        if (changed) root.ignored = ig;
        root.rawActive = act;
        root.active = act.filter(function (t) { return !root.ignored[t.h]; });
    }

    function fetch() {
        if (!Flags.torrentsOn || (root.pending && Date.now() - root.pendingSince < 8000)) return;
        root.pending = true;
        root.pendingSince = Date.now();
        var xhr = new XMLHttpRequest();
        xhr.timeout = 3000;
        xhr.onreadystatechange = function () {
            if (xhr.readyState !== XMLHttpRequest.DONE) return;
            root.pending = false;
            if (!Flags.torrentsOn) return;
            // qBittorrent fermé, tué ou réponse illisible : liste vide, la bulle disparaît.
            var raw = [];
            if (xhr.status === 200) {
                try { raw = JSON.parse(xhr.responseText); } catch (e) { raw = []; }
                if (!Array.isArray(raw)) raw = [];
            }
            root.apply(raw);
        };
        xhr.open("GET", root.api + "/torrents/info");
        xhr.send();
    }

    Timer {
        id: poll
        running: Flags.torrentsOn
        repeat: true
        triggeredOnStart: true
        interval: root.moving ? 2000 : 10000
        onTriggered: root.fetch()
    }
    // Suivi coupé dans Réglages › Comportement : plus d'interrogation, la bulle disparaît.
    Connections {
        target: Flags
        function onTorrentsOnChanged() {
            if (Flags.torrentsOn) return;
            root.rawActive = []; root.active = []; root.done = null; root.prev = ({});
        }
    }
    Timer { id: doneTimer; interval: 9000; onTriggered: if (root.hovered) doneTimer.restart(); else root.done = null }

    Process {
        id: ctl
        function run(op, hash) {
            command = ["curl", "-s", "-m", "5", "-X", "POST", "--data", "hashes=" + hash, root.api + "/torrents/" + op];
            running = true;
        }
    }
}
