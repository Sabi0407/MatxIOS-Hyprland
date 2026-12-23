.pragma library
/**
 * Moteur de la fenêtre « Calculatrice » (réécrit le 22/12/2026) : saisie d'une expression entière, comme les calculatrices
 * d'Android et d'iOS 18+, avec priorité des opérations, parenthèses (fermées toutes seules au calcul), résultat en direct
 * et fonctions scientifiques. Tout est pur : press(état, touche) renvoie un NOUVEL état, sans effet de bord, donc testable
 * avec node hors de Quickshell. Jamais d'eval : un analyseur à descente récursive parcourt les jetons.
 *
 * Touches : "0".."9" "." · "+" "-" "*" "/" "^" · "(" ")" · "sqrt" "sq" (x²) "sin" "cos" "tan" (en degrés) "ln" "log"
 *           "pi" "e" · "pct" (%) "neg" (±) · "back" (effacer) · "C" (tout effacer) · "=".
 * État : toks (jetons de l'expression), done (vient d'afficher un résultat), prev (expression calculée, « 12 × 7 = »),
 *        res (dernier résultat, texte brut), err, entry (dernier calcul fait, à ranger dans l'historique ; null sinon).
 * Jeton : { t: "num", s } · { t: "op", v } · { t: "(" } · { t: ")" } · { t: "fn", v } · { t: "const", v } · { t: "pct" } · { t: "sq" }
 */

var MAX_DIGITS = 15;
var SYM = { "+": "+", "-": "−", "*": "×", "/": "÷", "^": "^" };
var FNS = ["sqrt", "sin", "cos", "tan", "ln", "log"];

function init() { return { toks: [], done: false, prev: "", res: null, err: false, entry: null }; }

function clone(s) {
    return { toks: s.toks.map(function (k) { return { t: k.t, s: k.s, v: k.v }; }), done: s.done, prev: s.prev, res: s.res, err: s.err, entry: null };
}

/** Nombre → texte brut à 12 chiffres significatifs (0,1 + 0,2 donne 0,3) ; null si ce n'est pas un nombre. */
function raw(v) {
    if (typeof v !== "number" || !isFinite(v)) return null;
    var r = parseFloat(v.toPrecision(12));
    if (r === 0) r = 0;
    var a = Math.abs(r);
    return (a >= 1e15 || (a !== 0 && a < 1e-9)) ? r.toExponential() : String(r);
}

/** Texte brut → affichage français : espaces fines tous les 3 chiffres, virgule décimale. Garde une saisie en cours (« 12, »). */
function pretty(t) {
    if (t === null || t === undefined) return "";
    var m = /^(-?)(\d*)(\.\d*)?(e[+-]\d+)?$/.exec(String(t));
    if (!m) return String(t);
    var ip = (m[2] || (m[3] ? "0" : "")).replace(/\B(?=(\d{3})+(?!\d))/g, "\u202f");
    return (m[1] ? "−" : "") + ip + (m[3] ? "," + m[3].slice(1) : "") + (m[4] || "");
}

// ── Lecture d'une expression (descente récursive) ──────────────────────────────────────────────────────────────────
function rad(x) { return x * Math.PI / 180; }
function snap(v) { return Math.abs(v) < 1e-12 ? 0 : v; }
function callFn(f, x) {
    if (f === "sqrt") return x < 0 ? NaN : Math.sqrt(x);
    if (f === "sin") return snap(Math.sin(rad(x)));
    if (f === "cos") return snap(Math.cos(rad(x)));
    if (f === "tan") { var c = snap(Math.cos(rad(x))); return c === 0 ? NaN : snap(Math.sin(rad(x))) / c; }
    if (f === "ln") return x <= 0 ? NaN : Math.log(x);
    if (f === "log") return x <= 0 ? NaN : Math.log(x) / Math.LN10;
    return NaN;
}

/** Valeur des jetons ; { ok, v, ops } — ops compte les vraies opérations (un nombre seul n'est pas un calcul). */
function evaluate(toks) {
    var i = 0, ops = 0;
    function peek() { return toks[i]; }
    function isOp(k, v) { return k && k.t === "op" && k.v === v; }
    function expr() {
        var a = term();
        while (peek() && (isOp(peek(), "+") || isOp(peek(), "-"))) {
            var o = toks[i++].v; ops++;
            var b = term();
            // a ± b % = a ± a × b / 100 (comme les calculatrices de poche)
            var bv = b.pct ? a.v * b.v : b.v;
            a = { v: o === "+" ? a.v + bv : a.v - bv, pct: false };
        }
        return a;
    }
    function term() {
        var a = unary();
        while (peek() && (isOp(peek(), "*") || isOp(peek(), "/"))) {
            var o = toks[i++].v; ops++;
            var b = unary();
            a = { v: o === "*" ? a.v * b.v : (b.v === 0 ? NaN : a.v / b.v), pct: false };
        }
        return a;
    }
    function unary() {
        if (peek() && isOp(peek(), "-")) { i++; var u = unary(); return { v: -u.v, pct: u.pct }; }
        if (peek() && isOp(peek(), "+")) { i++; return unary(); }
        return power();
    }
    function power() {
        var b = postfix();
        if (peek() && isOp(peek(), "^")) { i++; ops++; var e = unary(); return { v: Math.pow(b.v, e.v), pct: false }; }
        return b;
    }
    function postfix() {
        var p = primary();
        while (peek() && (peek().t === "pct" || peek().t === "sq")) {
            var k = toks[i++]; ops++;
            p = k.t === "pct" ? { v: p.v / 100, pct: true } : { v: p.v * p.v, pct: false };
        }
        return p;
    }
    function primary() {
        var k = peek();
        if (!k) throw "fin";
        if (k.t === "num") {
            i++;
            if (k.s === "-" || k.s === "" || k.s === ".") throw "nombre";
            return { v: parseFloat(k.s), pct: false };
        }
        if (k.t === "const") { i++; return { v: k.v === "pi" ? Math.PI : Math.E, pct: false }; }
        if (k.t === "fn") {
            i++; ops++;
            if (peek() && peek().t === "(") i++;
            var x = expr();
            if (peek() && peek().t === ")") i++;   // parenthèse absente en fin : fermée d'office
            return { v: callFn(k.v, x.v), pct: false };
        }
        if (k.t === "(") {
            i++;
            var y = expr();
            if (peek() && peek().t === ")") i++;
            return { v: y.v, pct: false };
        }
        throw "jeton";
    }
    try {
        if (!toks.length) return { ok: false, v: NaN, ops: 0 };
        var r = expr();
        if (i < toks.length) return { ok: false, v: NaN, ops: ops };
        return { ok: isFinite(r.v), v: r.v, ops: ops };
    } catch (e) {
        return { ok: false, v: NaN, ops: ops };
    }
}

// ── Saisie ─────────────────────────────────────────────────────────────────────────────────────────────────────────
function last(s) { return s.toks.length ? s.toks[s.toks.length - 1] : null; }
/** Le dernier jeton termine une valeur (on peut y accrocher une opération, ou une multiplication implicite). */
function endsValue(s) {
    var k = last(s);
    return !!k && ((k.t === "num" && /\d/.test(k.s)) || k.t === ")" || k.t === "const" || k.t === "pct" || k.t === "sq");
}
function openCount(s) {
    var n = 0;
    s.toks.forEach(function (k) { if (k.t === "(") n++; else if (k.t === ")") n--; });
    return n;
}
/** Après un résultat : une valeur repart de zéro, une opération continue avec le résultat (comme Android). */
function restart(s, keepResult) {
    var r = s.res;
    s.done = false;
    s.prev = "";
    s.toks = keepResult && r !== null ? [{ t: "num", s: r }] : [];
    return s;
}
function implicitTimes(s) { if (endsValue(s)) s.toks.push({ t: "op", v: "*" }); }

function press(st, key) {
    var s = clone(st);
    if (s.err) { s = init(); if (key === "C" || key === "back") return s; }
    var k = last(s), v;

    if (/^[0-9]$/.test(key) || key === ".") {
        if (s.done) restart(s, false);
        k = last(s);
        if (k && k.t === "num") {
            if (key === ".") { if (k.s.indexOf(".") < 0 && k.s.indexOf("e") < 0) k.s += (/\d$/.test(k.s) ? "." : "0."); return s; }
            if (k.s.replace(/[^0-9]/g, "").length >= MAX_DIGITS || k.s.indexOf("e") >= 0) return s;
            if (k.s === "0") k.s = key; else if (k.s === "-0") k.s = "-" + key; else k.s += key;
            return s;
        }
        implicitTimes(s);
        s.toks.push({ t: "num", s: key === "." ? "0." : key });
        return s;
    }
    if (key === "+" || key === "-" || key === "*" || key === "/" || key === "^") {
        if (s.done) restart(s, true);
        k = last(s);
        if (!k) { if (key === "-") s.toks.push({ t: "op", v: "-" }); return s; }
        if (k.t === "op") {
            // « 5 × − 3 » : moins après × ÷ ^ = signe du nombre suivant ; sinon l'opération remplace la précédente.
            if (key === "-" && k.v !== "+" && k.v !== "-") s.toks.push({ t: "op", v: "-" });
            else if (s.toks.length > 1) k.v = key;
            return s;
        }
        if (k.t === "(" || k.t === "fn") { if (key === "-") s.toks.push({ t: "op", v: "-" }); return s; }
        if (k.t === "num" && !/\d/.test(k.s)) return s;
        s.toks.push({ t: "op", v: key });
        return s;
    }
    if (key === "(") {
        if (s.done) restart(s, false);
        implicitTimes(s);
        s.toks.push({ t: "(" });
        return s;
    }
    if (key === ")") {
        if (s.done || openCount(s) <= 0 || !endsValue(s)) return s;
        s.toks.push({ t: ")" });
        return s;
    }
    if (FNS.indexOf(key) >= 0) {
        if (s.done) {
            // Fonction appliquée au résultat : « √(81) ».
            var r = s.res; restart(s, false);
            s.toks.push({ t: "fn", v: key }, { t: "(" });
            if (r !== null) s.toks.push({ t: "num", s: r }, { t: ")" });
            return s;
        }
        implicitTimes(s);
        s.toks.push({ t: "fn", v: key }, { t: "(" });
        return s;
    }
    if (key === "pi" || key === "e") {
        if (s.done) restart(s, false);
        implicitTimes(s);
        s.toks.push({ t: "const", v: key });
        return s;
    }
    if (key === "pct" || key === "sq") {
        if (s.done) restart(s, true);
        if (!endsValue(s)) return s;
        s.toks.push({ t: key });
        return s;
    }
    if (key === "neg") {
        if (s.done) { v = s.res !== null ? -parseFloat(s.res) : 0; restart(s, false); s.toks.push({ t: "num", s: raw(v) || "0" }); return s; }
        k = last(s);
        if (k && k.t === "num") { k.s = k.s.charAt(0) === "-" ? k.s.slice(1) : "-" + k.s; return s; }
        implicitTimes(s);
        s.toks.push({ t: "num", s: "-" });
        return s;
    }
    if (key === "back") {
        if (s.done) { s.done = false; s.prev = ""; return s; }
        k = last(s);
        if (!k) return s;
        if (k.t === "num" && k.s.length > 1 && k.s.indexOf("e") < 0) { k.s = k.s.slice(0, -1); if (k.s === "-") s.toks.pop(); return s; }
        s.toks.pop();
        // « sin( » s'efface d'un coup
        if (k.t === "(" && last(s) && last(s).t === "fn") s.toks.pop();
        return s;
    }
    if (key === "C") return init();
    if (key === "=") {
        if (s.done || !s.toks.length) return s;
        var ev = evaluate(s.toks);
        if (!ev.ok) {
            if (ev.ops === 0 && !endsValue(s)) return s;   // saisie incomplète : on attend
            var f = init(); f.err = true; f.prev = display(s); return f;
        }
        var t = raw(ev.v);
        if (ev.ops > 0) s.entry = { e: display(s), r: t };
        s.prev = display(s) + " =";
        s.res = t;
        s.done = true;
        s.toks = [{ t: "num", s: t }];
        return s;
    }
    return s;
}

// ── Affichage ──────────────────────────────────────────────────────────────────────────────────────────────────────
function tokText(k) {
    if (k.t === "num") return k.s === "-" ? "−" : pretty(k.s);
    if (k.t === "op") return SYM[k.v];
    if (k.t === "fn") return k.v === "sqrt" ? "√" : k.v;
    if (k.t === "const") return k.v === "pi" ? "π" : "e";
    if (k.t === "pct") return "%";
    if (k.t === "sq") return "²";
    return k.t;
}
/** Expression lisible : « 12 × (3 + √(4)) ». Le « − » d'une soustraction a des espaces, le signe d'un nombre non. */
function display(s) {
    var out = "", toks = s.toks;
    for (var i = 0; i < toks.length; i++) {
        var k = toks[i], txt = tokText(k);
        var binary = k.t === "op" && k.v !== "^" && i > 0 && toks[i - 1].t !== "op" && toks[i - 1].t !== "(" && toks[i - 1].t !== "fn";
        out += binary ? " " + txt + " " : txt;
    }
    return out;
}
/** Ligne principale : l'expression en cours, ou le résultat après « = ». */
function shown(s) {
    if (s.err) return "Erreur";
    if (s.done) return pretty(s.res);
    return s.toks.length ? display(s) : "0";
}
/** Résultat en direct (gris, sous l'expression) : seulement s'il y a un vrai calcul et qu'il aboutit. */
function preview(s) {
    if (s.done || s.err || !s.toks.length) return "";
    var ev = evaluate(s.toks);
    return ev.ok && ev.ops > 0 ? pretty(raw(ev.v)) : "";
}
/** Valeur numérique courante (copie, conversion) : résultat, sinon aperçu, sinon dernier nombre saisi ; NaN si aucune. */
function value(s) {
    if (s.err) return NaN;
    if (s.done) return parseFloat(s.res);
    var ev = evaluate(s.toks);
    if (ev.ok) return ev.v;
    return NaN;
}
/** Texte à copier : point décimal, sans espaces. */
function valueText(s) { var v = value(s); return isFinite(v) ? raw(v) : ""; }

/** Insère un nombre (historique, conversion, coller) : remplace le résultat affiché, sinon s'ajoute à l'expression. */
function insertNumber(st, t) {
    var s = clone(st);
    if (s.err) s = init();
    if (s.done) restart(s, false);
    var k = last(s);
    if (k && k.t === "num" && !/\d/.test(k.s)) { k.s = (k.s === "-" && String(t).charAt(0) !== "-" ? "-" : "") + t; return s; }
    implicitTimes(s);
    s.toks.push({ t: "num", s: String(t) });
    return s;
}

/** Colle un nombre (« 1 234,5 », « -3.2 ») ; l'état reste inchangé si le texte n'en est pas un. */
function paste(st, text) {
    var t = String(text || "").replace(/[\s\u202f\u00a0]/g, "").replace(",", ".").replace("−", "-");
    if (!/^-?\d+(\.\d+)?(e[+-]?\d+)?$/i.test(t)) return st;
    return insertNumber(st, t);
}

/** Touche du clavier (texte tapé) → nom de touche du moteur, "" si rien. */
function keyFromText(t) {
    if (t.length !== 1) return "";
    if (t >= "0" && t <= "9") return t;
    if (t === "." || t === ",") return ".";
    if ("+-*/=^()".indexOf(t) >= 0) return t;
    if (t === "x" || t === "X" || t === "×") return "*";
    if (t === ":" || t === "÷") return "/";
    if (t === "−") return "-";
    if (t === "%") return "pct";
    if (t === "c" || t === "C") return "C";
    if (t === "p" || t === "π") return "pi";
    if (t === "r" || t === "√") return "sqrt";
    return "";
}

if (typeof module !== "undefined") module.exports = { init: init, press: press, evaluate: evaluate, display: display, shown: shown,
    preview: preview, value: value, valueText: valueText, insertNumber: insertNumber, paste: paste, keyFromText: keyFromText, raw: raw, pretty: pretty };
