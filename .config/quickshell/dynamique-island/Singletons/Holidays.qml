pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io

/**
 * Jours fériés français et vacances scolaires pour le calendrier de l'île.
 *
 *  - Fériés : calculés ici (dates fixes + Pâques et ses fêtes mobiles), sans
 *    réseau.
 *  - Vacances : data.education.gouv.fr (fr-en-calendrier-scolaire) pour la
 *    zone Flags.schoolZone, mises en cache dans ~/.cache/dynamique-island/
 *    vacances-<zone>.json et relues au plus une fois par semaine. Les dates
 *    de l'API sont en UTC : début = premier jour de vacances, fin = jour de
 *    reprise (exclu).
 *
 * Clés de jour au format « AAAA-MM-JJ », comme Calendar.qml (dateKey).
 */
Singleton {
    id: root

    readonly property string zone: Flags.schoolZone || "C"
    readonly property string cacheFile: (Quickshell.env("XDG_CACHE_HOME") || (Quickshell.env("HOME") + "/.cache"))
        + "/dynamique-island/vacances-" + root.zone + ".json"

    /** [{ start, end, label }] : end exclu (jour de la rentrée). */
    property var vacations: []

    function pad(n) { return n < 10 ? "0" + n : "" + n; }
    function keyOf(d) { return d.getFullYear() + "-" + pad(d.getMonth() + 1) + "-" + pad(d.getDate()); }

    // ── Jours fériés ─────────────────────────────────────────────────────
    // Cache modifié sur place (pas réassigné) : réassigner une propriété pendant l'évaluation
    // d'une liaison (ferie() dans le calendrier) provoquait une boucle de liaison.
    readonly property var _feriesCache: ({})
    function feriesOf(year) {
        if (root._feriesCache[year]) return root._feriesCache[year];
        // Pâques (algorithme de Meeus/Jones/Butcher)
        var a = year % 19, b = Math.floor(year / 100), c = year % 100;
        var d = Math.floor(b / 4), e = b % 4, f = Math.floor((b + 8) / 25);
        var g = Math.floor((b - f + 1) / 3), h = (19 * a + b - d - g + 15) % 30;
        var i = Math.floor(c / 4), k = c % 4, l = (32 + 2 * e + 2 * i - h - k) % 7;
        var m = Math.floor((a + 11 * h + 22 * l) / 451);
        var month = Math.floor((h + l - 7 * m + 114) / 31), day = ((h + l - 7 * m + 114) % 31) + 1;
        var easter = new Date(year, month - 1, day);
        function plus(n) { return root.keyOf(new Date(year, easter.getMonth(), easter.getDate() + n)); }
        var out = {};
        out[year + "-01-01"] = "Jour de l'an";
        out[plus(1)] = "Lundi de Pâques";
        out[year + "-05-01"] = "Fête du Travail";
        out[year + "-05-08"] = "Victoire 1945";
        out[plus(39)] = "Ascension";
        out[plus(50)] = "Lundi de Pentecôte";
        out[year + "-07-14"] = "Fête nationale";
        out[year + "-08-15"] = "Assomption";
        out[year + "-11-01"] = "Toussaint";
        out[year + "-11-11"] = "Armistice 1918";
        out[year + "-12-25"] = "Noël";
        root._feriesCache[year] = out;
        return out;
    }
    /** Nom du jour férié, sinon "". */
    function ferie(key) {
        if (!key) return "";
        return root.feriesOf(parseInt(key.slice(0, 4), 10))[key] || "";
    }

    // ── Vacances scolaires ───────────────────────────────────────────────
    /** Nom des vacances qui couvrent ce jour, sinon "". */
    function vacation(key) {
        if (!key) return "";
        for (var i = 0; i < root.vacations.length; i++) {
            var v = root.vacations[i];
            if (key >= v.start && key < v.end) return v.label;
        }
        return "";
    }

    function parse(text) {
        var res = [];
        try { res = JSON.parse(text).results || []; } catch (e) { return; }
        var seen = {}, out = [];
        for (var i = 0; i < res.length; i++) {
            var r = res[i];
            if (/enseignant/i.test(r.population || "")) continue;
            var start = root.keyOf(new Date(r.start_date)), end = root.keyOf(new Date(r.end_date));
            var label = String(r.description || "Vacances").trim();
            if (seen[label + start]) continue;
            seen[label + start] = true;
            out.push({ start: start, end: end, label: label });
        }
        root.vacations = out;
    }

    FileView {
        id: cache
        path: root.cacheFile
        printErrors: false
        watchChanges: true
        onFileChanged: reload()
        onLoaded: root.parse(cache.text())
        onLoadFailed: fetch.running = true
    }

    Process {
        id: fetch
        // Un an en arrière et toutes les années publiées ; group_by retire les
        // doublons par académie (sinon la limite de 100 coupe l'année suivante).
        command: ["sh", "-c",
            "f=\"$1\"; mkdir -p \"$(dirname \"$f\")\"; since=$(date -d '-1 year' +%F); "
            + "curl -fsS -m 20 -G 'https://data.education.gouv.fr/api/explore/v2.1/catalog/datasets/fr-en-calendrier-scolaire/records' "
            + "--data-urlencode 'select=description,start_date,end_date,population' "
            + "--data-urlencode 'group_by=description,start_date,end_date,population' "
            + "--data-urlencode \"where=zones=\\\"Zone $2\\\" and end_date>=\\\"$since\\\"\" "
            + "--data-urlencode 'order_by=start_date' --data-urlencode 'limit=100' -o \"$f.tmp\" && mv -f \"$f.tmp\" \"$f\"",
            "sh", root.cacheFile, root.zone]
    }

    /** Une fois par jour : rafraîchit le cache s'il a plus d'une semaine. */
    Timer {
        interval: 86400000
        running: true
        repeat: true
        triggeredOnStart: true
        onTriggered: stale.running = true
    }
    Process {
        id: stale
        command: ["sh", "-c", "[ -z \"$(find \"$1\" -mtime -7 2>/dev/null)\" ]", "sh", root.cacheFile]
        onExited: (code) => { if (code === 0) fetch.running = true; }
    }
    onZoneChanged: fetch.running = true
}
