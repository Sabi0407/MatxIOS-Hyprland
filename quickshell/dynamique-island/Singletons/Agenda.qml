pragma Singleton
import QtQuick
import Quickshell

/**
 * Agenda de l'île, calculé sur Events.all (événements de l'île + Proton) :
 *
 *  - `soon` : prochain événement à heure fixe qui commence dans 15 min ou
 *    moins (ou depuis moins de 5 min) → l'île au repos affiche son titre et
 *    le temps restant à la place de l'heure (Pill.qml, agendaTag).
 *  - Rappels : notification à chaque délai de `alarms` (VALARM Proton), sinon
 *    15 min avant ; bouton « Rejoindre » quand l'événement a un lien de visio.
 *  - `countdowns` : examens, partiels, rendus… des 60 prochains jours, pour le
 *    compte à rebours sous la grille du calendrier.
 */
Singleton {
    id: root

    readonly property int soonMin: 15
    readonly property int defaultAlarm: 15
    readonly property var deadlineRe: /examen|exam\b|partiel|rendu|soutenance|deadline|contr[ôo]le|\bds\b|oral|dossier à rendre|projet à rendre/i

    property date now: new Date()
    Timer {
        interval: 20000
        running: true
        repeat: true
        onTriggered: { root.now = new Date(); root.checkAlarms(); }
    }

    function pad(n) { return n < 10 ? "0" + n : "" + n; }
    function keyOf(d) { return d.getFullYear() + "-" + pad(d.getMonth() + 1) + "-" + pad(d.getDate()); }
    function at(key, hhmm) {
        var p = key.split("-"), t = hhmm.split(":");
        return new Date(+p[0], +p[1] - 1, +p[2], +t[0], +t[1]);
    }

    /** Événements à heure fixe d'aujourd'hui et demain, avec début/fin réels. */
    readonly property var timed: {
        var out = [], base = root.now;
        for (var k = 0; k < 2; k++) {
            var key = root.keyOf(new Date(base.getFullYear(), base.getMonth(), base.getDate() + k));
            var list = Events.forDate(key);
            for (var i = 0; i < list.length; i++) {
                var e = list[i];
                if (!e.time || e.date !== key && !e.recur) continue;   // jour de début seulement
                var start = root.at(key, e.time);
                var end = e.endTime ? root.at(key, e.endTime) : new Date(start.getTime() + 3600000);
                out.push({ key: key, start: start, end: end, text: e.text || "Événement",
                           link: e.link || "", alarms: e.alarms && e.alarms.length ? e.alarms : [root.defaultAlarm],
                           color: e.color || "" });
            }
        }
        out.sort(function (a, b) { return a.start - b.start; });
        return out;
    }

    /** { text, mins, progress, link, live } ou null. */
    readonly property var soon: {
        var t = root.now.getTime();
        for (var i = 0; i < root.timed.length; i++) {
            var e = root.timed[i];
            var mins = Math.ceil((e.start.getTime() - t) / 60000);
            if (mins > root.soonMin) break;
            // L'étiquette de la pilule s'efface à l'heure prévue du début ; la carte de survol garde le cours jusqu'à sa fin.
            if (mins > 0)
                return { text: e.text, mins: mins, link: e.link,
                         progress: Math.max(0, Math.min(1, 1 - mins / root.soonMin)) };
        }
        return null;
    }
    function soonLabel(s) {
        if (!s) return "";
        return s.mins <= 1 ? "dans 1 min" : "dans " + s.mins + " min";
    }

    // ── Rappels ──────────────────────────────────────────────────────────
    property var notified: ({})
    function checkAlarms() {
        var t = root.now.getTime(), seen = Object.assign({}, root.notified), changed = false;
        for (var i = 0; i < root.timed.length; i++) {
            var e = root.timed[i];
            for (var j = 0; j < e.alarms.length; j++) {
                var fire = e.start.getTime() - e.alarms[j] * 60000;
                var id = e.key + e.text + e.start.getTime() + "/" + e.alarms[j];
                // Fenêtre de 2 min : pas de rafale de vieux rappels au démarrage.
                if (t >= fire && t < fire + 120000 && !seen[id]) {
                    seen[id] = true;
                    changed = true;
                    root.notify(e);
                }
            }
        }
        if (changed) root.notified = seen;
    }
    function notify(e) {
        var mins = Math.max(0, Math.round((e.start.getTime() - Date.now()) / 60000));
        var body = (mins > 0 ? "Dans " + mins + " min" : "Maintenant") + " · "
            + root.pad(e.start.getHours()) + ":" + root.pad(e.start.getMinutes());
        // notify-send -A attend le choix : lancé détaché, il ouvre le lien si « Rejoindre ».
        Quickshell.execDetached(["sh", "-c",
            "if [ -n \"$3\" ]; then a=$(notify-send -a Calendrier -i x-office-calendar -A join=Rejoindre \"$1\" \"$2\"); "
            + "[ \"$a\" = join ] && xdg-open \"$3\"; else notify-send -a Calendrier -i x-office-calendar \"$1\" \"$2\"; fi",
            "sh", e.text, body, e.link]);
    }
    function join(link) { if (link) Quickshell.execDetached(["xdg-open", link]); }

    // ── Comptes à rebours (examens, rendus…) ─────────────────────────────
    readonly property var countdowns: {
        var out = [], today = new Date(root.now.getFullYear(), root.now.getMonth(), root.now.getDate());
        var seen = {};
        for (var d = 0; d <= 60 && out.length < 3; d++) {
            var day = new Date(today.getFullYear(), today.getMonth(), today.getDate() + d);
            var key = root.keyOf(day), list = Events.forDate(key);
            for (var i = 0; i < list.length && out.length < 3; i++) {
                var e = list[i];
                if (e.date !== key || !root.deadlineRe.test(e.text || "") || seen[e.text + key]) continue;
                seen[e.text + key] = true;
                out.push({ text: e.text, days: d,
                           label: d === 0 ? "aujourd'hui" : d === 1 ? "demain" : "dans " + d + " j" });
            }
        }
        return out;
    }

    /** Ouvre Proton Calendar sur un jour « AAAA-MM-JJ » (navigateur). */
    function openProton(key) {
        var p = (key || root.keyOf(new Date())).split("-");
        Quickshell.execDetached(["xdg-open", "https://calendar.proton.me/u/0/day/" + p[0] + "/" + (+p[1]) + "/" + (+p[2])]);
    }
}
