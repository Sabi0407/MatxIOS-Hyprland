/**
 * Conversions d'unités et de devises du lanceur : « 12 km en miles », « 20 c en f »,
 * « 5 go en mo », « 100 eur en usd ». Aucun eval : une expression régulière isole
 * « nombre unité en unité », puis des tables font le reste.
 *
 * evaluate(src, fx) → { ok, display, note, value, needFx }
 *   fx = { rates: { USD: 1.08, … } (pour 1 EUR), date: "2026-11-19" } ou null.
 *   needFx : la requête est une conversion de devises mais les taux manquent (le lanceur les télécharge).
 */

function fold(s) {
    s = String(s || "");
    var out = "";
    for (var i = 0; i < s.length; i++) {
        var c = s.charAt(i);
        out += c.charCodeAt(0) < 128 ? c.toLowerCase() : (c.normalize ? c.normalize("NFD").charAt(0) : c).toLowerCase();
    }
    return out;
}

// dimension → { base, units: { nom: facteur vers l'unité de base } }
var DIMS = {
    length: { label: "longueur", units: {
        m: 1, metre: 1, metres: 1, km: 1000, kilometre: 1000, kilometres: 1000, cm: 0.01, centimetre: 0.01, centimetres: 0.01,
        mm: 0.001, millimetre: 0.001, millimetres: 0.001, mi: 1609.344, mile: 1609.344, miles: 1609.344,
        ft: 0.3048, foot: 0.3048, feet: 0.3048, pied: 0.3048, pieds: 0.3048,
        "in": 0.0254, inch: 0.0254, inches: 0.0254, pouce: 0.0254, pouces: 0.0254, yd: 0.9144, yard: 0.9144, yards: 0.9144 } },
    mass: { label: "masse", units: {
        kg: 1, kilo: 1, kilos: 1, kilogramme: 1, kilogrammes: 1, g: 0.001, gramme: 0.001, grammes: 0.001, mg: 0.000001,
        t: 1000, tonne: 1000, tonnes: 1000, lb: 0.45359237, lbs: 0.45359237, pound: 0.45359237, pounds: 0.45359237,
        oz: 0.028349523125, once: 0.028349523125, onces: 0.028349523125 } },
    volume: { label: "volume", units: {
        l: 1, litre: 1, litres: 1, ml: 0.001, millilitre: 0.001, millilitres: 0.001, cl: 0.01, dl: 0.1,
        gal: 3.785411784, gallon: 3.785411784, gallons: 3.785411784, m3: 1000 } },
    speed: { label: "vitesse", units: {
        "m/s": 1, "km/h": 1 / 3.6, kmh: 1 / 3.6, kph: 1 / 3.6, mph: 0.44704, kn: 0.514444, noeud: 0.514444, noeuds: 0.514444, knot: 0.514444, knots: 0.514444 } },
    data: { label: "données", units: {
        o: 1, octet: 1, octets: 1, byte: 1, bytes: 1,
        ko: 1e3, kb: 1e3, mo: 1e6, mb: 1e6, go: 1e9, gb: 1e9, to: 1e12, tb: 1e12, po: 1e15, pb: 1e15,
        kio: 1024, kib: 1024, mio: 1048576, mib: 1048576, gio: 1073741824, gib: 1073741824, tio: 1099511627776, tib: 1099511627776 } },
    time: { label: "durée", units: {
        s: 1, sec: 1, seconde: 1, secondes: 1, ms: 0.001, min: 60, minute: 60, minutes: 60,
        h: 3600, heure: 3600, heures: 3600, j: 86400, jour: 86400, jours: 86400, d: 86400, day: 86400, days: 86400,
        sem: 604800, semaine: 604800, semaines: 604800, week: 604800, weeks: 604800, an: 31557600, ans: 31557600, year: 31557600, years: 31557600 } },
    area: { label: "surface", units: {
        m2: 1, "m²": 1, km2: 1e6, "km²": 1e6, cm2: 0.0001, "cm²": 0.0001, ha: 10000, hectare: 10000, hectares: 10000,
        acre: 4046.8564224, acres: 4046.8564224, ft2: 0.09290304, "ft²": 0.09290304, mi2: 2589988.110336, "mi²": 2589988.110336 } }
};

// Libellés d'affichage des unités (clé normalisée → texte)
var LABELS = { c: "°C", celsius: "°C", f: "°F", fahrenheit: "°F", k: "K", kelvin: "K", lbs: "lb", pound: "lb", pounds: "lb", feet: "ft", foot: "ft",
    metre: "m", metres: "m", kmh: "km/h", kph: "km/h", octet: "o", octets: "o", byte: "o", bytes: "o", kb: "ko", mb: "Mo", gb: "Go", tb: "To", mo: "Mo", go: "Go", to: "To", ko: "Ko" };

var TEMP = { c: "c", celsius: "c", f: "f", fahrenheit: "f", k: "k", kelvin: "k" };

var CUR_ALIAS = {
    "€": "EUR", euro: "EUR", euros: "EUR", eur: "EUR",
    "$": "USD", dollar: "USD", dollars: "USD", usd: "USD", "dollar americain": "USD", "dollars americains": "USD",
    "£": "GBP", "livre sterling": "GBP", "livres sterling": "GBP", gbp: "GBP",
    "¥": "JPY", yen: "JPY", yens: "JPY", jpy: "JPY",
    "franc suisse": "CHF", "francs suisses": "CHF", chf: "CHF",
    "dollar canadien": "CAD", "dollars canadiens": "CAD", cad: "CAD",
    "dollar australien": "AUD", "dollars australiens": "AUD", aud: "AUD",
    yuan: "CNY", yuans: "CNY", cny: "CNY", won: "KRW", wons: "KRW", krw: "KRW",
    roupie: "INR", roupies: "INR", inr: "INR", zloty: "PLN", zlotys: "PLN", pln: "PLN",
    "livre turque": "TRY", "livres turques": "TRY", try: "TRY"
};

function cleanUnit(u) {
    u = fold(u).replace(/°/g, "").replace(/\s+/g, " ").trim();
    return u;
}

function fmt(v) {
    if (!isFinite(v)) return "";
    var a = Math.abs(v);
    var s;
    if (a !== 0 && (a >= 1e15 || a < 1e-6)) s = v.toPrecision(6).replace(/\.?0+e/, "e").replace("e+", "e");
    else {
        s = String(Number(v.toPrecision(7)));
        if (s.indexOf("e") >= 0) s = v.toFixed(6);
    }
    var parts = s.split(".");
    var neg = parts[0].charAt(0) === "-";
    var ip = neg ? parts[0].slice(1) : parts[0];
    ip = ip.replace(/\B(?=(\d{3})+(?!\d))/g, " ");
    return (neg ? "-" : "") + ip + (parts[1] ? "," + parts[1] : "");
}

function findDim(u) {
    for (var d in DIMS) if (DIMS[d].units.hasOwnProperty(u)) return d;
    return "";
}

function label(u) {
    return LABELS.hasOwnProperty(u) ? LABELS[u] : u;
}

function currencyOf(u, fx) {
    if (CUR_ALIAS.hasOwnProperty(u)) return CUR_ALIAS[u];
    var up = u.toUpperCase();
    if (/^[A-Z]{3}$/.test(up) && (up === "EUR" || (fx && fx.rates && fx.rates[up]))) return up;
    return "";
}

var SPLIT = /^\s*(-?\d+(?:[.,]\d+)?)\s*([^\d\s][^\d]*?)\s+(?:en|in|to|vers|dans)\s+([^\d]+?)\s*$|^\s*(-?\d+(?:[.,]\d+)?)\s*([^\d\s][^\d]*?)\s*(?:->|→|=>|>)\s*([^\d]+?)\s*$/i;

function evaluate(src, fx) {
    var fail = { ok: false, display: "", note: "", value: NaN, needFx: false };
    if (!src) return fail;
    var m = SPLIT.exec(String(src));
    if (!m) return fail;
    var num = parseFloat(String(m[1] || m[4]).replace(",", "."));
    var from = cleanUnit(m[2] || m[5]), to = cleanUnit(m[3] || m[6]);
    if (!isFinite(num) || !from || !to) return fail;

    // Températures
    if (TEMP.hasOwnProperty(from) && TEMP.hasOwnProperty(to)) {
        var a = TEMP[from], b = TEMP[to], k;
        k = a === "c" ? num + 273.15 : a === "f" ? (num - 32) * 5 / 9 + 273.15 : num;
        var r = b === "c" ? k - 273.15 : b === "f" ? (k - 273.15) * 9 / 5 + 32 : k;
        return { ok: true, value: r, display: fmt(r) + " " + label(to), note: fmt(num) + " " + label(from) + " en " + label(to), needFx: false };
    }

    // Unités physiques
    var d1 = findDim(from), d2 = findDim(to);
    if (d1 && d1 === d2) {
        var base = num * DIMS[d1].units[from];
        var res = base / DIMS[d1].units[to];
        return { ok: true, value: res, display: fmt(res) + " " + label(to), note: fmt(num) + " " + label(from) + " en " + label(to) + " · " + DIMS[d1].label, needFx: false };
    }

    // Devises
    var c1 = currencyOf(from, fx), c2 = currencyOf(to, fx);
    if (!c1 || !c2) {
        // Deux codes de devises plausibles mais les taux ne sont pas encore là
        var p1 = /^[a-z]{3}$/.test(from) || CUR_ALIAS.hasOwnProperty(from), p2 = /^[a-z]{3}$/.test(to) || CUR_ALIAS.hasOwnProperty(to);
        if (p1 && p2 && (!fx || !fx.rates) && (CUR_ALIAS.hasOwnProperty(from) || CUR_ALIAS.hasOwnProperty(to)))
            return { ok: false, display: "", note: "", value: NaN, needFx: true, cur: true };
        return fail;
    }
    if (!fx || !fx.rates) return { ok: false, display: "", note: "", value: NaN, needFx: true, cur: true };
    var r1 = c1 === "EUR" ? 1 : fx.rates[c1], r2 = c2 === "EUR" ? 1 : fx.rates[c2];
    if (!r1 || !r2) return fail;
    var out = num / r1 * r2;
    var one = 1 / r1 * r2;
    var dt = fx.date ? String(fx.date).split("-").reverse().join("/") : "";
    return { ok: true, value: out, display: fmt(out) + " " + c2, note: "1 " + c1 + " = " + fmt(one) + " " + c2 + (dt ? " · BCE " + dt : ""), needFx: false, cur: true };
}

