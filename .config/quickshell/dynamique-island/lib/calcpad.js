.pragma library
/**
 * Moteur de la fenêtre « Calculatrice » : une calculatrice à l'ancienne (macOS / iOS), qui exécute chaque opération
 * dès qu'on appuie sur la suivante (2 + 3 × donne 5, puis × en attente), à l'inverse de lib/calc.js qui lit une
 * expression entière tapée dans le lanceur. Tout est pur : press(état, touche) renvoie un NOUVEL état, sans effet de bord,
 * donc facile à tester hors de Quickshell. Jamais d'eval.
 *
 * Touches : "0".."9" "." "+" "-" "*" "/" "=" "C" (C ou AC selon clearLabel) "neg" (±) "pct" (%) "back" (effacer un chiffre).
 * État : cur (nombre saisi ou résultat, texte brut), acc / op (opération en attente), fresh (le prochain chiffre repart de zéro),
 *        lastOp / lastArg (« = » répété : 2 + 3 = = donne 8), expr (ligne « 12 × 7 = »), done (vient d'afficher un résultat), err.
 */

var MAX_DIGITS = 15;
var SYM = { "+": "+", "-": "−", "*": "×", "/": "÷" };

function init() {
    return { cur: "0", acc: null, op: "", fresh: true, lastOp: "", lastArg: null, expr: "", done: false, err: false };
}

function copy(s) {
    return { cur: s.cur, acc: s.acc, op: s.op, fresh: s.fresh, lastOp: s.lastOp, lastArg: s.lastArg, expr: s.expr, done: s.done, err: s.err };
}

function apply(a, op, b) {
    if (op === "+") return a + b;
    if (op === "-") return a - b;
    if (op === "*") return a * b;
    if (op === "/") return b === 0 ? NaN : a / b;
    return b;
}

/** Nombre → texte brut à 12 chiffres significatifs (0,1 + 0,2 donne 0,3) ; null si ce n'est pas un nombre. */
function raw(v) {
    if (typeof v !== "number" || !isFinite(v)) return null;
    var r = parseFloat(v.toPrecision(12));
    if (r === 0) r = 0;
    var a = Math.abs(r);
    return (a >= 1e15 || (a !== 0 && a < 1e-9)) ? r.toExponential() : String(r);
}

/** Texte brut → affichage français : espaces fines tous les 3 chiffres, virgule décimale. */
function pretty(t) {
    if (t === null || t === undefined) return "";
    var m = /^(-?)(\d*)(\.\d*)?(e[+-]\d+)?$/.exec(String(t));
    if (!m) return String(t);
    var ip = (m[2] || "0").replace(/\B(?=(\d{3})+(?!\d))/g, "\u202f");
    return m[1] + ip + (m[3] ? "," + m[3].slice(1) : "") + (m[4] || "");
}

function shown(s) { return s.err ? "Erreur" : pretty(s.cur); }

/** Ligne du dessus : « 12 × 7 = », ou « 12 × » pendant la saisie du second nombre. */
function exprText(s) { return s.err ? "" : s.expr; }

/** « C » efface la saisie en cours, « AC » remet tout à zéro. */
function clearLabel(s) { return (!s.fresh && s.cur !== "0" && !s.err) ? "C" : "AC"; }

/** Opération en attente de son second nombre (touche à mettre en évidence), "" sinon. */
function pendingOp(s) { return s.op !== "" && s.fresh ? s.op : ""; }

/** Texte à copier : le nombre affiché, point décimal, sans espaces. */
function valueText(s) {
    if (s.err) return "";
    var v = parseFloat(s.cur);
    return isNaN(v) ? "" : String(v);
}

function fail(s) {
    s = init();
    s.err = true;
    return s;
}

function finish(s, r) {
    var t = raw(r);
    if (t === null) return fail(s);
    s.cur = t;
    s.fresh = true;
    s.done = true;
    return s;
}

function press(st, key) {
    var s = copy(st);
    if (s.err) {
        if (key === "C") return init();
        s = init();
    }
    var n;

    if (/^[0-9]$/.test(key)) {
        if (s.done) { s.expr = ""; s.done = false; }
        if (s.fresh) { s.cur = key; s.fresh = false; }
        else if (s.cur === "0") s.cur = key;
        else if (s.cur === "-0") s.cur = "-" + key;
        else if (s.cur.replace(/[^0-9]/g, "").length < MAX_DIGITS) s.cur += key;
        return s;
    }
    if (key === ".") {
        if (s.done) { s.expr = ""; s.done = false; }
        if (s.fresh) { s.cur = "0."; s.fresh = false; }
        else if (s.cur.indexOf(".") < 0 && s.cur.indexOf("e") < 0) s.cur += ".";
        return s;
    }
    if (key === "back") {
        if (!s.fresh) {
            s.cur = s.cur.slice(0, -1);
            if (s.cur === "" || s.cur === "-" || s.cur === "-0") s.cur = "0";
        }
        return s;
    }
    if (key === "neg") {
        if (s.fresh && s.op !== "") { s.cur = "-0"; s.fresh = false; }
        else if (s.cur.charAt(0) === "-") s.cur = s.cur.slice(1);
        else s.cur = "-" + s.cur;
        return s;
    }
    if (key === "pct") {
        n = parseFloat(s.cur);
        if (s.acc !== null && (s.op === "+" || s.op === "-")) n = s.acc * n / 100;
        else n = n / 100;
        var p = raw(n);
        if (p === null) return fail(s);
        s.cur = p;
        s.fresh = true;
        return s;
    }
    if (key === "C") {
        if (clearLabel(s) === "C") { s.cur = "0"; s.fresh = true; return s; }
        return init();
    }
    if (key === "+" || key === "-" || key === "*" || key === "/") {
        if (s.op !== "" && !s.fresh) {
            var r = raw(apply(s.acc, s.op, parseFloat(s.cur)));
            if (r === null) return fail(s);
            s.acc = parseFloat(r);
            s.cur = r;
        } else if (s.op === "") {
            s.acc = parseFloat(s.cur);
        }
        s.op = key;
        s.fresh = true;
        s.done = false;
        s.expr = pretty(raw(s.acc)) + " " + SYM[key];
        return s;
    }
    if (key === "=") {
        if (s.op !== "") {
            n = parseFloat(s.cur);
            s.expr = pretty(raw(s.acc)) + " " + SYM[s.op] + " " + pretty(raw(n)) + " =";
            var res = apply(s.acc, s.op, n);
            s.lastOp = s.op;
            s.lastArg = n;
            s.acc = null;
            s.op = "";
            return finish(s, res);
        }
        if (s.lastOp !== "") {
            var a = parseFloat(s.cur);
            s.expr = pretty(raw(a)) + " " + SYM[s.lastOp] + " " + pretty(raw(s.lastArg)) + " =";
            return finish(s, apply(a, s.lastOp, s.lastArg));
        }
        return s;
    }
    return s;
}

/** Colle un nombre (« 1 234,5 », « -3.2 ») comme saisie ; l'état reste inchangé si le texte n'en est pas un. */
function paste(st, text) {
    var t = String(text || "").replace(/[\s\u202f\u00a0]/g, "").replace(",", ".");
    if (!/^-?\d+(\.\d+)?$/.test(t) || t.replace(/[^0-9]/g, "").length > MAX_DIGITS) return st;
    var s = st.err ? init() : copy(st);
    if (s.done) { s.expr = ""; s.done = false; }
    s.cur = t;
    s.fresh = false;
    return s;
}

/** Touche du clavier (texte tapé) → nom de touche du moteur, "" si rien. */
function keyFromText(t) {
    if (t.length !== 1) return "";
    if (t >= "0" && t <= "9") return t;
    if (t === "." || t === ",") return ".";
    if (t === "+" || t === "-" || t === "*" || t === "/" || t === "=" ) return t;
    if (t === "x" || t === "X" || t === "×") return "*";
    if (t === ":" || t === "÷") return "/";
    if (t === "−") return "-";
    if (t === "%") return "pct";
    if (t === "c" || t === "C") return "C";
    return "";
}
