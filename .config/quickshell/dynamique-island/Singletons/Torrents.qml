pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import "../lib/format.js" as Fmt

/**
 * Téléchargements qBittorrent pour la bulle TorrentBubble : interroge l'API
 * Web locale (127.0.0.1:8080, sans mot de passe en local) toutes les 2 s.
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

    Process {
        id: poll
        running: Flags.torrentsOn
        command: ["sh", "-c",
            // qBittorrent fermé ou tué : curl échoue sans sortie et jq sur une
            // entrée vide « réussit » sans rien écrire → l'île gardait
            // l'ancienne liste. On envoie explicitement [] dans ce cas.
            'while :; do j=$(curl -sf -m 3 "$0/torrents/info" | jq -c "[.[] | {h: .hash, n: .name, p: .progress, d: .dlspeed, e: .eta, s: .size, st: .state}]" 2>/dev/null); [ -n "$j" ] && echo "$j" || echo "[]"; sleep 2; done',
            root.api]
        stdout: SplitParser {
            onRead: function (line) {
                var all;
                try { all = JSON.parse(line); } catch (e) { return; }
                if (!Array.isArray(all)) all = [];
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
        }
        onExited: if (Flags.torrentsOn) restart.start()
    }
    Timer { id: restart; interval: 10000; onTriggered: if (Flags.torrentsOn) poll.running = true }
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
