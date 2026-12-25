.pragma library
// Shared number/string formatting used across surfaces.

function pad2(n) {
    return String(n).padStart(2, "0");
}

/** "m:ss" for a duration in seconds, "h:mm:ss" from one hour up (jamais 65:03) ; 0 and below read as "0:00". */
function fmtDuration(sec) {
    if (!(sec > 0))
        return "0:00";
    var t = Math.floor(sec);
    if (t >= 3600)
        return Math.floor(t / 3600) + ":" + pad2(Math.floor((t % 3600) / 60)) + ":" + pad2(t % 60);
    return Math.floor(t / 60) + ":" + pad2(t % 60);
}

/** Battery percent for a BlueZ device, -1 when BlueZ has no reading. */
function batteryPct(d) {
    if (!d || d.battery === undefined || d.battery === null || d.battery <= 0)
        return -1;
    var b = d.battery;
    if (b <= 1)
        b = b * 100;
    return Math.round(b);
}
/** Octets en Go / Mo / Ko (base 1024, virgule décimale) : téléchargements et torrents. */
function fmtBytes(b) {
    if (b >= 1073741824) return (b / 1073741824).toFixed(2).replace(".", ",") + " Go";
    if (b >= 1048576) return (b / 1048576).toFixed(b >= 104857600 ? 0 : 1).replace(".", ",") + " Mo";
    return Math.max(1, Math.round(b / 1024)) + " Ko";
}

/** Débit en Mo/s ou Ko/s ; vide si nul. */
function fmtRate(b) {
    if (b <= 0) return "";
    return b >= 1048576 ? (b / 1048576).toFixed(1).replace(".", ",") + " Mo/s" : Math.round(b / 1024) + " Ko/s";
}

/** Temps restant : « < 1 min », « 12 min », « 2 h 05 » ; vide si inconnu (< 0). */
function fmtEta(sec) {
    if (sec < 0) return "";
    if (sec < 60) return "< 1 min";
    if (sec < 3600) return Math.round(sec / 60) + " min";
    return Math.floor(sec / 3600) + " h " + ("0" + Math.round((sec % 3600) / 60)).slice(-2);
}

/** Durée : « 1 h 05 », « 3 min 07 », « 42 s ». */
function fmtDur(sec) {
    sec = Math.max(0, Math.round(sec));
    var h = Math.floor(sec / 3600), m = Math.floor(sec % 3600 / 60), s = sec % 60;
    return h > 0 ? h + " h " + ("0" + m).slice(-2) : (m > 0 ? m + " min " + ("0" + s).slice(-2) : s + " s");
}

/** URL file:// (glisser-déposer) → chemin local, sans « / » final. */
function localPath(url) {
    var s = String(url);
    if (s.indexOf("file://") === 0) s = s.substring(7);
    return decodeURIComponent(s).replace(/\/+$/, "");
}

/** Date ISO → « à l'instant », « il y a 5 min », « il y a 3 h », puis « 04/12 21:30 » ; « jamais » si vide. */
function ago(iso) {
    if (!iso) return "jamais";
    var d = new Date(iso);
    if (isNaN(d.getTime())) return "—";
    var m = Math.round((Date.now() - d.getTime()) / 60000);
    if (m < 1) return "à l'instant";
    if (m < 60) return "il y a " + m + " min";
    if (m < 24 * 60) return "il y a " + Math.round(m / 60) + " h";
    return ("0" + d.getDate()).slice(-2) + "/" + ("0" + (d.getMonth() + 1)).slice(-2)
        + " " + ("0" + d.getHours()).slice(-2) + ":" + ("0" + d.getMinutes()).slice(-2);
}

/** Gigaoctets : « 3,5 Go », « 120 Go », « 1,3 To » (virgule décimale). */
function fmtGb(g) {
    return g >= 1000 ? (g / 1024).toFixed(1).replace(".", ",") + " To"
        : g.toFixed(g >= 100 ? 0 : 1).replace(".", ",") + " Go";
}

/** Nombre à `n` décimales, virgule décimale : « 29,1 ». */
function dec(v, n) {
    return v.toFixed(n).replace(".", ",");
}

/** Nom du fichier (ou du dossier) d'un chemin : « /a/b/c.mp4 » → « c.mp4 ». */
function baseName(p) {
    p = String(p || "");
    return p.substring(p.lastIndexOf("/") + 1);
}
