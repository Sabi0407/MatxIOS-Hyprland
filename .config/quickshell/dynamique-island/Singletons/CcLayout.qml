pragma Singleton
import QtQuick
import Quickshell
import "."

/**
 * Centre de contrôle : disposition de la carte Wi-Fi.
 *
 * La carte est une grille de `cols` colonnes ; chaque contrôle occupe un rectangle {id, x, y, w, h} en cases,
 * enregistré en JSON dans Flags.ccLayout (vide = disposition par défaut). Plus d'éditeur graphique (retiré le 11/12/2026) :
 * la disposition se change dans flags.json, île arrêtée.
 */
Singleton {
    id: root

    // ── Enregistré : ce que montre la vraie carte du centre de contrôle (Pill.qml) ──
    /** Dynamic V2 : grille fixe de 4 colonnes (tuiles 2×2 : Wi-Fi, Silence, Bluetooth, Filtre de nuit ; curseurs Luminosité et Volume ; notifications), comme la maquette. Réglages › Centre de contrôle reste valable pour les autres faces. */
    readonly property bool v2: Flags.dynamicV2
    /** Grille de 4 colonnes de Dynamic V2 : seulement si le contenu n'est pas celui de Bubble (Flags.ccSimpleContent). */
    readonly property bool grid2: Flags.dynamicV2 && !Flags.ccSimpleContent
    /** Blocs optionnels de Dynamic V2 (Réglages › Centre de contrôle) : [id, hauteur en cases]. L'ordre est celui de la carte, de haut en bas. */
    readonly property var v2Blocks: [["bk_xfer", 2], ["bk_home", 2], ["bk_sys", 2], ["bk_clip", 3]]
    function blockEnabled(id) { return Flags.ccBlocks.indexOf("\"" + id.substring(3) + "\"") >= 0; }
    /** Un bloc activé s'affiche seulement s'il a quelque chose à montrer (transfert, minuteur, éléments copiés). */
    function blockWanted(id) {
        if (!root.blockEnabled(id)) return false;
        if (id === "bk_xfer") return Torrents.busy || Downloads.busy;
        if (id === "bk_clip") return Cliphist.count > 0;
        return true;
    }
    readonly property var v2Items: {
        var it = [
            { id: "wifi", x: 0, y: 0, w: 2, h: 2 }, { id: "dnd", x: 2, y: 0, w: 2, h: 2 },
            { id: "bt", x: 0, y: 2, w: Cours.active ? 4 : 2, h: 2 }, { id: "nuit", x: 2, y: 2, w: 2, h: 2 },
            { id: "profil", x: 0, y: 4, w: 4, h: 2 },
            { id: "brightness", x: 0, y: 6, w: 4, h: 2 }, { id: "volume", x: 0, y: 8, w: 4, h: 2 }
        ];
        // Bloc Calendrier : désactivable (Réglages › Centre de contrôle › Blocs de Dynamic V2).
        if (Flags.ccCalendar) it.push({ id: "cal", x: 0, y: 10, w: 4, h: 3 });
        // Mode cours : plus de filtre de nuit ; le Bluetooth prend toute la rangée.
        if (Cours.active) it = it.filter(function (i) { return i.id !== "nuit"; });
        var y = Flags.ccCalendar ? 13 : 10;
        for (var i = 0; i < root.v2Blocks.length; i++) {
            var b = root.v2Blocks[i];
            if (!root.blockWanted(b[0])) continue;
            it.push({ id: b[0], x: 0, y: y, w: 4, h: b[1] });
            y += b[1];
        }
        it.push({ id: "notif", x: 0, y: y, w: 4, h: 6 });
        return it;
    }
    readonly property int liveCols: root.grid2 ? 4 : Math.max(4, Math.min(8, Flags.ccCols))
    /** Panneau latéral (notifications dans une 2e carte) : "left", "right" ou "" (notifications dans la grille). */
    readonly property string liveSide: (!Flags.dynamicV2 && (Flags.ccSide === "left" || Flags.ccSide === "right")) ? Flags.ccSide : ""
    /** Avec un panneau latéral, le bloc Notifications quitte la grille. */
    function withoutSide(arr, side) { return side === "" ? arr : arr.filter(function (i) { return i.id !== "notif"; }); }
    /** Mode cours : le filtre de nuit (tuile et icône d'en-tête) disparaît du centre de contrôle. */
    function withoutNight(arr) { return Cours.active ? arr.filter(function (i) { return i.id !== "nuit" && i.id !== "hnuit"; }) : arr; }
    /** Complet avec le contenu de Bubble : la disposition de Bubble n'a pas de bloc Notifications (la cloche ouvre le centre de notifications) ;
     *  dans le centre de contrôle de Complet il est ajouté en bas, pleine largeur, quand la disposition ne le place pas elle-même. */
    function withNotifBlock(arr) {
        if (!root.v2 || root.liveSide !== "") return arr;
        var bottom = 0;
        for (var i = 0; i < arr.length; i++) {
            if (arr[i].id === "notif") return arr;
            bottom = Math.max(bottom, arr[i].y + arr[i].h);
        }
        return arr.concat([{ id: "notif", x: 0, y: bottom, w: root.liveCols, h: 5 }]);
    }
    readonly property var liveItems: root.grid2 ? root.v2Items : root.withNotifBlock(root.withoutNight(root.withoutSide(root.parse(Flags.ccLayout, root.liveCols, Flags.ccVer), root.liveSide)))
    readonly property var liveHidden: root.grid2 ? [] : root.parseHidden(Flags.ccHidden)
    function liveFind(id) {
        for (var i = 0; i < root.liveItems.length; i++) if (root.liveItems[i].id === id) return root.liveItems[i];
        return null;
    }
    function liveHas(id) { return root.liveFind(id) !== null; }
    function liveIsHidden(id) { return root.liveHidden.indexOf(id) >= 0; }
    /** Hauteur d'une case de la grille, en pixels (avant échelle) : 30, soit deux cases (68 px avec l'écart, la hauteur d'un curseur d'origine) ≈ une tuile ou un curseur d'origine ; la largeur dépend du nombre de colonnes. */
    readonly property real cellH: 30
    /** Hauteur de case de la carte réelle : en Dynamic V2, 23 px, donc une tuile de 2 cases = 54 px (sa hauteur naturelle) et 8 px entre rangées. */
    readonly property real liveCellH: root.grid2 ? 23 : root.cellH

    readonly property var tileSizes: [[1, 1], [1, 2], [2, 2], [3, 2], [4, 2], [0, 2], [2, 3], [3, 3]]
    readonly property var catalog: ({
        hnuit:        { label: "Nuit (icône)",     glyph: "moon",     type: "icon", sizes: [[1, 1]], minW: 1, maxW: 1, minH: 1, maxH: 1, defW: 1, defH: 1 },
        hveille:      { label: "Veille (icône)",   glyph: "eye",      type: "icon", sizes: [[1, 1]], minW: 1, maxW: 1, minH: 1, maxH: 1, defW: 1, defH: 1 },
        hbatt:        { label: "Batterie (icône)", glyph: "battery",  type: "icon", sizes: [[1, 1]], minW: 1, maxW: 1, minH: 1, maxH: 1, defW: 1, defH: 1 },
        hmon:         { label: "Moniteur (icône)", glyph: "monitor",  type: "icon", sizes: [[1, 1]], minW: 1, maxW: 1, minH: 1, maxH: 1, defW: 1, defH: 1 },
        hcog:         { label: "Réglages (icône)", glyph: "cog",      type: "icon", sizes: [[1, 1]], minW: 1, maxW: 1, minH: 1, maxH: 1, defW: 1, defH: 1 },
        hpower:       { label: "Alimentation (icône)", glyph: "shutdown", type: "icon", sizes: [[1, 1]], minW: 1, maxW: 1, minH: 1, maxH: 1, defW: 1, defH: 1 },
        wifi:         { label: "Wi-Fi",            glyph: "wifi",     type: "tile" },
        bt:           { label: "Bluetooth",        glyph: "bluetooth", type: "tile" },
        energy:       { label: "Énergie",          glyph: "bolt",     type: "tile" },
        display:      { label: "Affichage",        glyph: "monitor",  type: "tile" },
        camera:       { label: "Caméra",           glyph: "webcam",   type: "tile" },
        profil:       { label: "Mode",           glyph: "sparkles", type: "tile" },
        mic:          { label: "Microphone",       glyph: "mic",      type: "tile" },
        dnd:          { label: "Silence",          glyph: "dnd",      type: "tile" },
        presentation: { label: "Présentation",     glyph: "tv",       type: "tile" },
        nuit:         { label: "Filtre de nuit",   glyph: "moon",     type: "tile" },
        veille:       { label: "Veille",           glyph: "eye",      type: "tile" },
        verrou:       { label: "Verrouiller",      glyph: "lock",     type: "tile" },
        brightness:   { label: "Luminosité",       glyph: "sun",      type: "slider", sizes: [[0, 1]], minW: 0, maxW: 0, minH: 1, maxH: 1, defW: 0, defH: 1 },
        volume:       { label: "Volume",           glyph: "speaker",  type: "slider", sizes: [[0, 1]], minW: 0, maxW: 0, minH: 1, maxH: 1, defW: 0, defH: 1 },
        media:        { label: "Lecteur média",    glyph: "music",    type: "media",  sizes: [[2, 2], [4, 2], [0, 2], [3, 4], [4, 5], [0, 5], [0, 7]], minW: 2, maxW: 0, minH: 2, maxH: 10, defW: 0, defH: 5 },
        notif:        { label: "Notifications",    glyph: "bell",     type: "notif",  sizes: [[2, 3], [3, 3], [4, 3], [0, 3], [0, 5], [0, 7], [0, 9]], minW: 2, maxW: 0, minH: 3, maxH: 14, defW: 0, defH: 5 },
        cal:          { label: "Calendrier",       glyph: "calendar", type: "cal",    sizes: [[0, 3]], minW: 0, maxW: 0, minH: 3, maxH: 3, defW: 0, defH: 3 },
        bk_xfer:      { label: "Transferts",       glyph: "download", type: "blk",    sizes: [[0, 2]], minW: 0, maxW: 0, minH: 2, maxH: 2, defW: 0, defH: 2 },
        bk_home:      { label: "Homelab",          glyph: "server",   type: "blk",    sizes: [[0, 2]], minW: 0, maxW: 0, minH: 2, maxH: 2, defW: 0, defH: 2 },
        bk_sys:       { label: "Système",          glyph: "gauge",    type: "blk",    sizes: [[0, 2]], minW: 0, maxW: 0, minH: 2, maxH: 2, defW: 0, defH: 2 },
        bk_clip:      { label: "Presse-papiers",   glyph: "clipboard", type: "blk",   sizes: [[0, 3]], minW: 0, maxW: 0, minH: 3, maxH: 3, defW: 0, defH: 3 },
        fold:         { label: "Plus de réglages", glyph: "chevron-down", type: "fold", sizes: [[0, 1]], minW: 0, maxW: 0, minH: 1, maxH: 1, defW: 0, defH: 1 }
    })
    readonly property var order: ["hnuit", "hveille", "hbatt", "hmon", "hcog", "hpower", "wifi", "bt", "energy", "display", "camera", "profil", "mic", "dnd", "presentation", "nuit", "veille", "verrou", "brightness", "volume", "fold", "media", "notif"]

    function spec(id) {
        var c = root.catalog[id];
        if (!c) return null;
        if (c.type === "tile")
            return { label: c.label, glyph: c.glyph, type: "tile", sizes: root.tileSizes, minW: 1, maxW: 0, minH: 1, maxH: 4, defW: 2, defH: 2 };
        return c;
    }
    function typeOf(id) { var c = root.catalog[id]; return c ? c.type : ""; }
    /** Tuiles retirées du pli « Plus de réglages » (Flags.ccHidden). */
    function parseHidden(str) { try { var a = JSON.parse(str); return Array.isArray(a) ? a : []; } catch (e) { return []; } }

    function hit(a, b) { return a.x < b.x + b.w && b.x < a.x + a.w && a.y < b.y + b.h && b.y < a.y + a.h; }
    function isFree(arr, it, ignoreId, cols) {
        if (it.x < 0 || it.y < 0 || it.w < 1 || it.h < 1 || it.x + it.w > cols) return false;
        for (var i = 0; i < arr.length; i++)
            if (arr[i].id !== ignoreId && root.hit(it, arr[i])) return false;
        return true;
    }
    function firstFree(arr, w, h, cols) {
        for (var y = 0; y < 200; y++)
            for (var x = 0; x + w <= cols; x++)
                if (root.isFree(arr, { x: x, y: y, w: w, h: h }, "", cols)) return { x: x, y: y };
        return { x: 0, y: 0 };
    }
    /** Taille bornée par les limites du type (sans tenir compte de la position). */
    function clampSize(id, w, h, cols) {
        var sp = root.spec(id);
        if (!sp) return null;
        var maxW = sp.maxW <= 0 ? cols : Math.min(sp.maxW, cols);
        var minW = sp.minW <= 0 ? cols : Math.min(sp.minW, cols);
        w = Math.max(minW, Math.min(maxW, Math.round(w)));
        h = Math.max(sp.minH, Math.min(sp.maxH, Math.round(h)));
        if (sp.type === "slider" && w < 2 && h < 3) h = 3;
        if (sp.type === "tile" && w > 1 && h < 2) h = 2;
        return { w: w, h: h };
    }
    /** Ramène un élément dans les bornes de son type et de la grille. */
    function clampItem(it, cols) {
        var sz = root.clampSize(it.id, it.w, it.h, cols);
        if (!sz) return null;
        var x = Math.max(0, Math.min(cols - sz.w, Math.round(it.x)));
        var y = Math.max(0, Math.round(it.y));
        return { id: it.id, x: x, y: y, w: sz.w, h: sz.h };
    }
    /** Borne chaque élément et déplace ceux qui se chevauchent vers la première place libre. */
    function fit(arr, cols) {
        var out = [], pending = [], seen = {};
        for (var i = 0; i < arr.length; i++) {
            var c = root.clampItem(arr[i], cols);
            if (!c || seen[c.id]) continue;
            seen[c.id] = true;
            if (root.isFree(out, c, c.id, cols)) out.push(c);
            else pending.push(c);
        }
        for (var j = 0; j < pending.length; j++) {
            var p = pending[j], pos = root.firstFree(out, p.w, p.h, cols);
            out.push({ id: p.id, x: pos.x, y: pos.y, w: p.w, h: p.h });
        }
        return out;
    }
    /** Anciennes dispositions : le bloc « header » est remplacé par ses six icônes, retirables une à une. */
    function migrate(arr, cols) {
        var out = [];
        for (var i = 0; i < arr.length; i++) {
            if (arr[i] && arr[i].id === "header") {
                var y = arr[i].y | 0, rx = Math.max(2, cols - 4);
                out.push({ id: "hnuit", x: 0, y: y, w: 1, h: 1 }, { id: "hveille", x: 1, y: y, w: 1, h: 1 },
                         { id: "hbatt", x: rx, y: y, w: 1, h: 1 }, { id: "hmon", x: rx + 1, y: y, w: 1, h: 1 },
                         { id: "hcog", x: rx + 2, y: y, w: 1, h: 1 }, { id: "hpower", x: rx + 3, y: y, w: 1, h: 1 });
            } else out.push(arr[i]);
        }
        return out;
    }
    /** Grille v1 (cases de 46 px) vers v2 (28 px) : positions et hauteurs doublées, icônes restant sur une rangée. */
    function migrateV1(arr) {
        return arr.map(function (i) {
            var isIcon = root.typeOf(i.id) === "icon";
            return { id: i.id, x: i.x, y: (i.y | 0) * 2, w: i.w, h: isIcon ? 1 : (i.h | 0) * 2 };
        });
    }
    /** Dispositions d'avant le pli (ccVer < 3) : un pli pleine largeur est posé juste au-dessus de Son, le reste descend d'une rangée. */
    function addFold(arr, cols) {
        for (var i = 0; i < arr.length; i++) if (arr[i].id === "fold") return arr;
        var vy = -1, bottom = 0;
        for (i = 0; i < arr.length; i++) {
            if (arr[i].id === "volume") vy = arr[i].y;
            bottom = Math.max(bottom, arr[i].y + arr[i].h);
        }
        if (vy < 0) vy = bottom;
        var out = arr.map(function (o) { return { id: o.id, x: o.x, y: o.y >= vy ? o.y + 1 : o.y, w: o.w, h: o.h }; });
        out.push({ id: "fold", x: 0, y: vy, w: cols, h: 1 });
        return out;
    }
    function parse(str, cols, ver) {
        if (ver === undefined) ver = Flags.ccVer;
        if (str && str.length) {
            try {
                var a = JSON.parse(str);
                if (Array.isArray(a)) {
                    var m = root.migrate(a, cols);
                    var arr = ver < 2 ? root.compact(root.fit(root.migrateV1(m), cols), cols) : root.fit(m, cols);
                    arr = ver < 3 ? root.fit(root.addFold(arr, cols), cols) : arr;
                    // Version 4 : les curseurs Luminosité / Volume ont une taille fixe (1 rangée) ; les anciennes dispositions où ils
                    // faisaient 2 ou 3 rangées laissent des trous une fois ramenés à 1 : on les comble une fois.
                    return ver < 4 ? root.compact(arr, cols) : arr;
                }
            } catch (e) {}
        }
        return root.defaultLayout(cols);
    }
    /** Disposition d'origine : icônes rapides, Wi-Fi + Bluetooth, deux curseurs, notifications. */
    function defaultLayout(cols) {
        var half = Math.floor(cols / 2), rx = Math.max(2, cols - 4);
        return [
            { id: "hnuit", x: 0, y: 0, w: 1, h: 1 },
            { id: "hveille", x: 1, y: 0, w: 1, h: 1 },
            { id: "hbatt", x: rx, y: 0, w: 1, h: 1 },
            { id: "hmon", x: rx + 1, y: 0, w: 1, h: 1 },
            { id: "hcog", x: rx + 2, y: 0, w: 1, h: 1 },
            { id: "hpower", x: rx + 3, y: 0, w: 1, h: 1 },
            { id: "wifi", x: 0, y: 1, w: cols - half, h: 2 },
            { id: "bt", x: cols - half, y: 1, w: half, h: 2 },
            { id: "brightness", x: 0, y: 3, w: cols, h: 2 },
            { id: "fold", x: 0, y: 5, w: cols, h: 1 },
            { id: "volume", x: 0, y: 6, w: cols, h: 2 },
            { id: "notif", x: 0, y: 8, w: cols, h: 5 }
        ];
    }
    /** Remonte chaque élément autant qu'il peut, sans changer de colonne (fonction pure). */
    function compact(arr, cols) {
        var src = arr.map(function (i) { return { id: i.id, x: i.x, y: i.y, w: i.w, h: i.h }; }).sort(function (a, b) { return a.y - b.y || a.x - b.x; }), out = [];
        for (var i = 0; i < src.length; i++) {
            var it = src[i], placed = false;
            for (var y = 0; y <= it.y && !placed; y++) {
                var cand = { id: it.id, x: it.x, y: y, w: it.w, h: it.h };
                if (root.isFree(out, cand, it.id, cols)) { out.push(cand); placed = true; }
            }
            if (!placed) out.push(it);
        }
        return out;
    }
}
