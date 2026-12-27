.pragma library
// Calculs de la vue d'ensemble (surfaces/WorkspaceOverview.qml) : place des fenêtres dans les mini-écrans, voisine au clavier,
// premier bureau libre. Aucun accès à Hyprland ici : tout arrive en argument.

/** Colonnes de mini-écrans pour n cases. */
function colonnes(n) {
    return n <= 1 ? 1 : (n === 2 || n === 4) ? 2 : n <= 9 ? 3 : 4;
}

/**
 * Place les fenêtres d'un bureau dans un mini-écran W×H.
 *   wins    : [{ id, x, y, w, h, floating, fullscreen, focus, group }] en coordonnées de Hyprland (focus : 0 = la plus récente)
 *   ecran   : { x, y, w, h } de l'écran du bureau, mêmes coordonnées
 *   defile  : disposition « défilant » : le ruban entier est montré, réduit s'il dépasse de l'écran
 *   bande   : hauteur visible des fenêtres cachées derrière une autre (une à la fois, onglets, plein écran)
 * Rend { rects: { id: {x, y, w, h, z, fond} }, cadre: {x, y, w, h} ou null (partie visible du ruban) } ;
 * fond = rang dans la pile, 0 = devant.
 */
function placer(wins, ecran, W, H, defile, bande) {
    var plein = wins.some(function (w) { return w.fullscreen; });
    var vx = ecran.x, vw = ecran.w, cadre = null;
    if (defile && !plein) {
        var a = ecran.x, b = ecran.x + ecran.w;
        wins.forEach(function (w) { if (!w.floating) { a = Math.min(a, w.x); b = Math.max(b, w.x + w.w); } });
        if (b - a > ecran.w + 4) { vx = a; vw = b - a; }
    }
    var k = Math.min(W / vw, H / ecran.h);
    var ox = (W - vw * k) / 2, oy = (H - ecran.h * k) / 2;
    if (vw !== ecran.w) cadre = { x: ox + (ecran.x - vx) * k, y: oy, w: ecran.w * k, h: ecran.h * k };

    // Fenêtres à la même place : une pile, la plus récente devant, le haut des autres dépasse et reste cliquable.
    var piles = {}, ordre = [];
    wins.forEach(function (w) {
        var cle = plein ? "plein"
            : (w.group && w.group.length > 1) ? "groupe " + w.group.slice().sort()[0]
            : w.floating ? "seule " + w.id
            : [w.x, w.y, w.w, w.h].map(Math.round).join(" ");
        if (!piles[cle]) { piles[cle] = []; ordre.push(cle); }
        piles[cle].push(w);
    });
    function rang(w) { return w.focus >= 0 ? Math.min(w.focus, 499) : 499; }
    var rects = {};
    ordre.forEach(function (cle) {
        var p = piles[cle].slice().sort(function (a, b) { return (b.fullscreen ? 1 : 0) - (a.fullscreen ? 1 : 0) || rang(a) - rang(b); });
        var n = p.length, t = p[0];
        var x = ox + (t.x - vx) * k, y = oy + (t.y - ecran.y) * k, w = Math.max(12, t.w * k), h = Math.max(10, t.h * k);
        var pas = n > 1 ? Math.min(bande, h * 0.45 / (n - 1)) : 0;
        var marge = n > 1 ? Math.min(bande * 0.5, w * 0.2 / (n - 1)) : 0;
        var base = (p.some(function (f) { return f.floating; }) && !plein ? 1000 : 0) + 500 - rang(t);
        p.forEach(function (f, i) {
            var dy = (n - 1 - i) * pas;
            rects[f.id] = { x: x + i * marge, y: y + dy, w: w - 2 * i * marge, h: h - dy, z: base + (n - i) / (n + 1), fond: i };
        });
    });
    return { rects: rects, cadre: cadre };
}

/**
 * Fenêtre voisine dans une direction : points = [{ id, x, y }] (centres), dx / dy = -1, 0 ou 1. La plus proche dans le sens
 * demandé, en pénalisant l'écart de travers. Rend l'id de départ s'il n'y a rien de ce côté.
 */
function voisine(points, depart, dx, dy) {
    var de = null;
    for (var i = 0; i < points.length; i++) if (points[i].id === depart) de = points[i];
    if (!de) return points.length ? points[0].id : "";
    var mieux = depart, cout = Infinity;
    points.forEach(function (p) {
        var devant = (p.x - de.x) * dx + (p.y - de.y) * dy;
        if (p.id === depart || devant <= 1) return;
        var travers = Math.abs(dx !== 0 ? p.y - de.y : p.x - de.x);
        if (travers > devant * 3) return;
        var c = devant + 2 * travers;
        if (c < cout) { cout = c; mieux = p.id; }
    });
    return mieux;
}

/** Premier bureau libre de 1 à 10, d'abord dans la moitié du bureau actif si deux écrans sont allumés (6 à 10 = écran externe) ; 0 = aucun. */
function libre(occupes, actif, deuxEcrans) {
    var ordre = [1, 2, 3, 4, 5, 6, 7, 8, 9, 10];
    if (deuxEcrans && actif > 5) ordre = [6, 7, 8, 9, 10, 1, 2, 3, 4, 5];
    for (var i = 0; i < ordre.length; i++)
        if (occupes.indexOf(ordre[i]) < 0 && ordre[i] !== actif) return ordre[i];
    return 0;
}
