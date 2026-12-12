/**
 * Recherche et classement des applis du lanceur.
 *
 * Paliers de pertinence d'un nom (plus petit = meilleur), insensibles à la casse
 * et aux accents (« ecran » trouve « Écran ») :
 *   0  le nom COMMENCE par la saisie
 *   1  un MOT du nom commence par la saisie (« code » → « Visual Studio Code »)
 *   2  initiales des mots (« vsc » → « Visual Studio Code »)
 *   3  genericName / mots-clés de l'appli (sous-chaîne, indices choisis par l'appli)
 *   4  sous-chaîne dans le nom
 *   5  sous-séquence du nom, 3 lettres mini, qui part d'un début de mot (« ffx » → « Firefox »)
 *   6  une faute de frappe (permutation, lettre en trop, manquante ou fausse) sur un début de mot,
 *      4 lettres mini (« firefx », « chormium »)
 *  99  aucun rapport
 *
 * Usage (fichier launcher-usage.json) : { id: { n, t, q: { requête: [n, t] } } }.
 *   n = compteur de lancements, t = date du dernier calcul (ms), q = requêtes tapées
 *   avant de choisir cette appli. Les compteurs perdent la moitié de leur poids tous les
 *   HALF_LIFE_DAYS jours : une appli abandonnée finit par redescendre.
 *   Ancien format { id: nombre } : migré par migrate().
 */

var HALF_LIFE_DAYS = 14;
var MAX_QUERY_KEYS = 12;
var DAY_MS = 86400000;

function foldChar(c) {
    var d = c.normalize ? c.normalize("NFD").charAt(0) : c;
    return d.toLowerCase();
}

/** Minuscules sans accents, même longueur que l'entrée (les indices restent valables). */
function fold(s) {
    s = String(s === undefined || s === null ? "" : s);
    var out = "";
    for (var i = 0; i < s.length; i++) {
        var c = s.charAt(i);
        out += c.charCodeAt(0) < 128 ? c.toLowerCase() : foldChar(c);
    }
    return out;
}

function isWordChar(c) {
    return /[a-z0-9]/.test(c) || c.charCodeAt(0) > 127;
}

/** Positions où commence un mot du nom (n est déjà plié). */
function wordStarts(n) {
    var out = [];
    for (var i = 0; i < n.length; i++)
        if (isWordChar(n.charAt(i)) && (i === 0 || !isWordChar(n.charAt(i - 1))))
            out.push(i);
    return out;
}

/** Distance d'édition (Damerau, permutation de 2 lettres = 1) bornée à 2. */
function editDist(a, b) {
    var la = a.length, lb = b.length;
    if (Math.abs(la - lb) > 1) return 2;
    var prev2 = null, prev = [], cur = [], i, j;
    for (j = 0; j <= lb; j++) prev.push(j);
    for (i = 1; i <= la; i++) {
        cur = [i];
        for (j = 1; j <= lb; j++) {
            var cost = a.charAt(i - 1) === b.charAt(j - 1) ? 0 : 1;
            var v = Math.min(prev[j] + 1, cur[j - 1] + 1, prev[j - 1] + cost);
            if (i > 1 && j > 1 && a.charAt(i - 1) === b.charAt(j - 2) && a.charAt(i - 2) === b.charAt(j - 1))
                v = Math.min(v, prev2[j - 2] + 1);
            cur.push(v);
        }
        prev2 = prev;
        prev = cur;
    }
    return prev[lb];
}

/** Sous-séquence de q dans n, qui commence à un début de mot et reste serrée. Renvoie les indices ou null. */
function subsequence(n, q, starts) {
    var best = null;
    for (var k = 0; k < starts.length; k++) {
        if (n.charAt(starts[k]) !== q.charAt(0)) continue;
        var idx = [starts[k]], p = starts[k] + 1, ok = true;
        for (var i = 1; i < q.length; i++) {
            var f = n.indexOf(q.charAt(i), p);
            if (f < 0) { ok = false; break; }
            idx.push(f);
            p = f + 1;
        }
        if (ok && idx[idx.length - 1] - idx[0] + 1 <= q.length * 3) {
            if (!best || idx[idx.length - 1] - idx[0] < best[best.length - 1] - best[0]) best = idx;
        }
    }
    return best;
}

/**
 * Palier du NOM seul + indices des lettres à surligner. q est la saisie pliée et nettoyée.
 * { tier, idx: [positions] } ; tier 99 = aucun rapport.
 */
function matchName(name, q) {
    var n = fold(name);
    var none = { tier: 99, idx: [] };
    if (!q) return none;
    function range(from, len) { var r = []; for (var i = 0; i < len; i++) r.push(from + i); return r; }
    if (n.indexOf(q) === 0) return { tier: 0, idx: range(0, q.length) };
    var starts = wordStarts(n);
    for (var w = 1; w < starts.length; w++)
        if (n.substr(starts[w], q.length) === q) return { tier: 1, idx: range(starts[w], q.length) };
    var qc = q.replace(/\s+/g, "");
    if (qc.length >= 2 && qc.length <= starts.length) {
        var ini = "";
        for (var a = 0; a < starts.length; a++) ini += n.charAt(starts[a]);
        if (ini.indexOf(qc) === 0) return { tier: 2, idx: starts.slice(0, qc.length) };
    }
    var sub = n.indexOf(q);
    if (sub >= 0) return { tier: 4, idx: range(sub, q.length) };
    if (qc.length >= 3) {
        var seq = subsequence(n, qc, starts);
        if (seq) return { tier: 5, idx: seq };
    }
    if (q.length >= 4) {
        for (var s = 0; s < starts.length; s++) {
            var rest = n.substr(starts[s]);
            for (var d = -1; d <= 1; d++) {
                var len = q.length + d;
                if (len < 3 || len > rest.length) continue;
                if (editDist(rest.substr(0, len), q) <= 1) return { tier: 6, idx: [] };
            }
        }
    }
    return none;
}

/** Palier de l'entrée : le meilleur entre le nom et genericName / mots-clés (palier 3). */
function score(e, q) {
    q = fold(q).trim();
    if (!q) return 0;
    var t = matchName(e.name, q).tier;
    if (t <= 2) return t;
    var extras = [];
    if (e.genericName) extras.push(String(e.genericName));
    if (e.keywords) for (var i = 0; i < e.keywords.length; i++) extras.push(String(e.keywords[i]));
    for (var j = 0; j < extras.length; j++)
        if (fold(extras[j]).indexOf(q) !== -1) return Math.min(t, 3);
    return t;
}

/** Plages [début, fin[ des lettres à surligner dans le nom (tableau vide si aucune). */
function highlight(name, q) {
    q = fold(q).trim();
    var m = matchName(name, q);
    if (m.tier === 99 || m.idx.length === 0) return [];
    var out = [], from = m.idx[0], prev = m.idx[0];
    for (var i = 1; i < m.idx.length; i++) {
        if (m.idx[i] !== prev + 1) { out.push([from, prev + 1]); from = m.idx[i]; }
        prev = m.idx[i];
    }
    out.push([from, prev + 1]);
    return out;
}

/** Texte enrichi (StyledText) : nom échappé, lettres trouvées en gras et dans la couleur `color`. */
function styled(name, q, color) {
    name = String(name === undefined || name === null ? "" : name);
    function esc(s) { return s.replace(/&/g, "&amp;").replace(/</g, "&lt;").replace(/>/g, "&gt;"); }
    var r = highlight(name, q);
    if (!r.length) return esc(name);
    var out = "", pos = 0;
    for (var i = 0; i < r.length; i++) {
        out += esc(name.slice(pos, r[i][0]));
        out += "<font color=\"" + color + "\"><b>" + esc(name.slice(r[i][0], r[i][1])) + "</b></font>";
        pos = r[i][1];
    }
    return out + esc(name.slice(pos));
}

// ───────── Usage : compteurs avec décroissance, mémoire par requête ─────────

function decay(n, t, now) {
    if (!n) return 0;
    if (!t) return n;
    var age = Math.max(0, now - t);
    return n * Math.pow(0.5, age / (HALF_LIFE_DAYS * DAY_MS));
}

/** Ancien format { id: nombre } → nouveau. Les gros compteurs sont tassés (racine) pour que les anciennes habitudes pèsent moins. */
function migrate(usage, now) {
    var out = {};
    usage = usage || {};
    for (var id in usage) {
        var v = usage[id];
        if (typeof v === "number") out[id] = { n: 3 * Math.sqrt(v), t: now, q: {} };
        else if (v && typeof v === "object") out[id] = v;
    }
    return out;
}

/** Poids actuel d'une appli (lancements récents). */
function uses(usage, e, now) {
    if (!usage || !e || !e.id) return 0;
    var u = usage[e.id];
    if (typeof u === "number") return u;
    return u ? decay(u.n, u.t, now === undefined ? Date.now() : now) : 0;
}

/** Poids des requêtes déjà tapées qui commencent par la saisie (« f » retrouve ce qu'on choisit après « fir »). */
function queryBoost(usage, e, qf, now) {
    if (!qf || !usage || !e || !e.id) return 0;
    var u = usage[e.id];
    if (!u || typeof u !== "object" || !u.q) return 0;
    var sum = 0;
    for (var k in u.q)
        if (k.indexOf(qf) === 0) sum += decay(u.q[k][0], u.q[k][1], now);
    return sum;
}

/** Enregistre un lancement : compteur global + requête tapée. Modifie et renvoie `usage`. */
function recordLaunch(usage, id, query, now) {
    usage = usage || {};
    var u = usage[id];
    if (typeof u === "number") u = { n: 3 * Math.sqrt(u), t: now, q: {} };
    if (!u || typeof u !== "object") u = { n: 0, t: now, q: {} };
    u.n = decay(u.n, u.t, now) + 1;
    u.t = now;
    u.q = u.q || {};
    var key = fold(query).trim();
    if (key) {
        var cur = u.q[key];
        u.q[key] = [(cur ? decay(cur[0], cur[1], now) : 0) + 1, now];
        var keys = Object.keys(u.q);
        if (keys.length > MAX_QUERY_KEYS) {
            keys.sort(function (a, b) { return decay(u.q[a][0], u.q[a][1], now) - decay(u.q[b][0], u.q[b][1], now); });
            for (var i = 0; i < keys.length - MAX_QUERY_KEYS; i++) delete u.q[keys[i]];
        }
    }
    usage[id] = u;
    return usage;
}

/**
 * Classement : palier (relevé à 0 quand la requête a déjà mené à cette appli au moins
 * deux fois), applis ouvertes d'abord à palier égal, poids de la requête, usage récent, ordre alphabétique.
 * isRunning(e) est facultatif.
 */
function rank(entries, query, usage, isRunning, now) {
    usage = usage || {};
    now = now === undefined ? Date.now() : now;
    var q = fold(query).trim();
    var rows = [];
    for (var i = 0; i < entries.length; i++) {
        var e = entries[i];
        if (e.noDisplay) continue;
        var tier = q ? score(e, q) : 0;
        var qb = q ? queryBoost(usage, e, q, now) : 0;
        if (tier === 99 && qb >= 1) tier = 3;
        if (tier === 99) continue;
        if (qb >= 1.5 && tier > 0) tier = 0;
        rows.push({ e: e, t: tier, r: isRunning && isRunning(e) ? 0 : 1, qb: qb, u: uses(usage, e, now), name: String(e.name || "").toLowerCase() });
    }
    rows.sort(function (a, b) {
        if (a.t !== b.t) return a.t - b.t;
        if (a.r !== b.r) return a.r - b.r;
        if (Math.abs(a.qb - b.qb) > 0.01) return b.qb - a.qb;
        if (Math.abs(a.u - b.u) > 0.01) return b.u - a.u;
        return a.name.localeCompare(b.name);
    });
    return rows.map(function (x) { return x.e; });
}
