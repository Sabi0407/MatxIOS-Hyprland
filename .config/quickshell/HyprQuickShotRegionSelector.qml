import QtQuick
import Quickshell.Hyprland
import Quickshell.Widgets
import "dynamique-island/Singletons"
import "dynamique-island/components"

/**
 * Sélection d'une zone (modes Zone et Texte) en trois temps :
 *  1. viser : réticule + loupe (pixels réels), le point visé s'aimante aux bords des fenêtres et de l'écran ;
 *  2. tracer : souris (glisser) ou clavier (Espace, flèches, Espace) ;
 *  3. ajuster : le cadre reste posé avec 8 poignées (glisser une poignée = redimensionner, glisser
 *     l'intérieur = déplacer, cliquer dehors = recommencer). Entrée ou double clic dedans = capturer.
 * Clavier : flèches = 1 px (Maj = 10 px) ; sur un cadre posé, flèches = déplacer, Ctrl+flèches = taille.
 * Alt maintenu = pas d'aimantation. Échap (géré par HyprQuickShot) : abandonne le cadre, puis ferme.
 */
Item {
    id: root

    signal regionSelected(real x, real y, real width, real height)

    // Propriétés du shader d'assombrissement
    property real dimOpacity: 0.6
    property real borderRadius: 10.0
    property real outlineThickness: 2.0
    property url fragmentShader: Qt.resolvedUrl("HyprQuickShot-dimming.frag.qsb")
    /** Image figée de l'écran (FreezeScreen.frozenView) : source de la loupe. */
    property Item sourceView: null
    /** Écran capturé : ses fenêtres donnent les bords aimantés. */
    property var monitor: Hyprland.focusedMonitor

    // Cadre de sélection
    property real selectionX: 0
    property real selectionY: 0
    property real selectionWidth: 0
    property real selectionHeight: 0

    /** Tracé initial en cours (souris enfoncée, ou Espace au clavier). */
    property bool selecting: false
    /** Cadre posé, ajustable avant la capture. */
    property bool editing: false
    /** Geste en cours : "", "draw", "move" ou une poignée (tl, t, tr, r, br, b, bl, l). */
    property string drag: ""
    property point startPos
    property var startRect: ({ x: 0, y: 0, w: 0, h: 0 })
    property real grabDX: 0
    property real grabDY: 0

    // Pointeur (souris ou flèches du clavier)
    property real mouseX: 0
    property real mouseY: 0
    /** Faux tant que la souris n'a pas bougé : pas de réticule planté en (0, 0). */
    property bool hasPointer: false
    /** Le pointeur vient du clavier : le réticule reste affiché même si la souris n'est pas sur l'écran. */
    property bool kbPointer: false

    // ── Bords aimantés ───────────────────────────────────────────────────────────
    readonly property real snapDist: 8
    property bool snapOff: false
    readonly property var snapLines: {
        var xs = [0, width], ys = [0, height];
        var mon = monitor ? monitor.lastIpcObject : null;
        var ws = monitor && monitor.activeWorkspace ? monitor.activeWorkspace.toplevels.values : [];
        if (mon) {
            for (var i = 0; i < ws.length; i++) {
                var o = ws[i] ? ws[i].lastIpcObject : null;
                if (!o || !o.at || !o.size) continue;
                var x = o.at[0] - mon.x, y = o.at[1] - mon.y;
                xs.push(x, x + o.size[0]);
                ys.push(y, y + o.size[1]);
            }
        }
        return { xs: xs, ys: ys };
    }
    function snap(v, arr) {
        if (snapOff) return v;
        var best = v, bd = snapDist + 1;
        for (var i = 0; i < arr.length; i++) {
            var d = Math.abs(arr[i] - v);
            if (d < bd) { bd = d; best = arr[i]; }
        }
        return bd <= snapDist ? best : v;
    }
    function sx(v) { return snap(v, snapLines.xs); }
    function sy(v) { return snap(v, snapLines.ys); }
    /** Point visé, aimanté : c'est là que le réticule et la loupe se placent. */
    readonly property real aimX: sx(mouseX)
    readonly property real aimY: sy(mouseY)

    // ── Gestes ───────────────────────────────────────────────────────────────────
    function clamp(v, lo, hi) { return Math.max(lo, Math.min(hi, v)); }
    function setRect(x, y, w, h) { selectionX = x; selectionY = y; selectionWidth = w; selectionHeight = h; }
    function reset() { editing = false; selecting = false; drag = ""; setRect(0, 0, 0, 0); }
    function confirm() {
        if (!editing) return;
        editing = false;
        regionSelected(Math.round(selectionX), Math.round(selectionY), Math.round(selectionWidth), Math.round(selectionHeight));
    }
    function beginDraw(x, y) {
        editing = false; selecting = true; drag = "draw";
        startPos = Qt.point(x, y);
        setRect(x, y, 0, 0);
    }
    function updateDraw(x, y) {
        setRect(Math.min(startPos.x, x), Math.min(startPos.y, y), Math.abs(x - startPos.x), Math.abs(y - startPos.y));
    }
    function endDraw() {
        selecting = false; drag = "";
        if (selectionWidth >= 4 && selectionHeight >= 4) editing = true;
        else reset();
    }
    /** Ce qu'il y a sous le pointeur quand un cadre est posé : une poignée, "move" (intérieur) ou "". */
    function handleAt(x, y) {
        if (!editing) return "";
        var L = selectionX, T = selectionY, R = L + selectionWidth, B = T + selectionHeight;
        var mx = (L + R) / 2, my = (T + B) / 2, r = 10;
        var pts = [["tl", L, T], ["t", mx, T], ["tr", R, T], ["r", R, my], ["br", R, B], ["b", mx, B], ["bl", L, B], ["l", L, my]];
        for (var i = 0; i < pts.length; i++)
            if (Math.abs(x - pts[i][1]) <= r && Math.abs(y - pts[i][2]) <= r) return pts[i][0];
        return (x > L && x < R && y > T && y < B) ? "move" : "";
    }
    function applyResize(h, x, y) {
        var r = startRect, L = r.x, T = r.y, R = r.x + r.w, B = r.y + r.h;
        if (h.indexOf("l") >= 0) L = Math.min(sx(x), R - 4);
        if (h.indexOf("r") >= 0) R = Math.max(sx(x), L + 4);
        if (h.indexOf("t") >= 0) T = Math.min(sy(y), B - 4);
        if (h.indexOf("b") >= 0) B = Math.max(sy(y), T + 4);
        L = clamp(L, 0, width); R = clamp(R, 0, width); T = clamp(T, 0, height); B = clamp(B, 0, height);
        setRect(L, T, R - L, B - T);
    }
    function applyMove(x, y) {
        var w = selectionWidth, h = selectionHeight;
        var nx = clamp(x - grabDX, 0, width - w), ny = clamp(y - grabDY, 0, height - h);
        var sl = sx(nx), sr = sx(nx + w) - w, st = sy(ny), sb = sy(ny + h) - h;
        nx = sl !== nx ? sl : (sr !== nx ? sr : nx);
        ny = st !== ny ? st : (sb !== ny ? sb : ny);
        setRect(clamp(nx, 0, width - w), clamp(ny, 0, height - h), w, h);
    }

    // ── Clavier ──────────────────────────────────────────────────────────────────
    focus: visible
    onVisibleChanged: if (visible) forceActiveFocus()
    Keys.onPressed: (e) => {
        const d = (e.modifiers & Qt.ShiftModifier) ? 10 : 1;
        const dx = e.key === Qt.Key_Left ? -d : (e.key === Qt.Key_Right ? d : 0);
        const dy = e.key === Qt.Key_Up ? -d : (e.key === Qt.Key_Down ? d : 0);
        if (e.key === Qt.Key_Return || e.key === Qt.Key_Enter) {
            if (selecting) endDraw();
            else if (editing) confirm();
            e.accepted = true;
        } else if (e.key === Qt.Key_Space) {
            if (selecting) endDraw();
            else { hasPointer = true; kbPointer = true; beginDraw(aimX, aimY); }
            e.accepted = true;
        } else if (dx !== 0 || dy !== 0) {
            if (editing && (e.modifiers & Qt.ControlModifier)) {
                setRect(selectionX, selectionY, clamp(selectionWidth + dx, 4, width - selectionX), clamp(selectionHeight + dy, 4, height - selectionY));
            } else if (editing) {
                setRect(clamp(selectionX + dx, 0, width - selectionWidth), clamp(selectionY + dy, 0, height - selectionHeight), selectionWidth, selectionHeight);
            } else {
                // Pas d'aimantation au clavier : on avance pixel par pixel, à partir du point visé.
                mouseX = clamp((kbPointer ? mouseX : aimX) + dx, 0, width - 1);
                mouseY = clamp((kbPointer ? mouseY : aimY) + dy, 0, height - 1);
                hasPointer = true; kbPointer = true; snapOff = true;
                if (selecting) updateDraw(mouseX, mouseY);
            }
            e.accepted = true;
        }
    }

    // 1. Fond : écran net dans la zone, flouté + voilé hors de la zone, contour à l'accent (QuickShotScene.qml)
    QuickShotScene {
        anchors.fill: parent
        z: 0
        sourceView: root.sourceView
        selX: root.selectionX
        selY: root.selectionY
        selW: root.selectionWidth
        selH: root.selectionHeight
        radius: root.borderRadius
        dimOpacity: root.dimOpacity
        outlineThickness: 1.6
    }

    // 2. Poignées du cadre posé : petites, visibles seulement quand le pointeur est près du cadre (ou pendant un geste)
    readonly property bool nearFrame: editing && (drag !== "" || (hasPointer && mouseX >= selectionX - 28 && mouseX <= selectionX + selectionWidth + 28
        && mouseY >= selectionY - 28 && mouseY <= selectionY + selectionHeight + 28))
    Repeater {
        model: root.editing ? ["tl", "t", "tr", "r", "br", "b", "bl", "l"] : []
        delegate: Rectangle {
            required property string modelData
            readonly property real px: modelData.indexOf("l") >= 0 ? root.selectionX
                : (modelData.indexOf("r") >= 0 ? root.selectionX + root.selectionWidth : root.selectionX + root.selectionWidth / 2)
            readonly property real py: modelData.indexOf("t") >= 0 ? root.selectionY
                : (modelData.indexOf("b") >= 0 ? root.selectionY + root.selectionHeight : root.selectionY + root.selectionHeight / 2)
            readonly property bool hot: mouseArea.zone === modelData
            z: 4
            width: hot ? 11 : 7; height: width; radius: width / 2
            x: px - width / 2; y: py - height / 2
            color: hot ? Dyn.primary : Qt.lighter(Dyn.primary, 1.25)
            border.width: 1
            border.color: Qt.rgba(0, 0, 0, 0.55)
            opacity: root.nearFrame ? 1 : 0
            visible: opacity > 0.01
            Behavior on opacity { NumberAnimation { duration: 160; easing.type: Easing.OutCubic } }
            Behavior on width { NumberAnimation { duration: 100 } }
        }
    }

    // 3. Réticule : quatre branches fines à l'accent de l'île, centre vide avec un point,
    //    liseré sombre pour rester lisible sur fond clair. Il saute sur un bord quand il s'y aimante.
    Item {
        id: reticle
        z: 5
        visible: root.hasPointer && (mouseArea.containsMouse || root.kbPointer) && mouseArea.zone === "" && root.drag !== "move"
        x: Math.round(root.aimX)
        y: Math.round(root.aimY)
        readonly property real gap: 4
        readonly property real arm: 9
        readonly property real th: 1.5
        /** Retour sans texte quand le point s'aimante sur un nouveau bord : un anneau s'écarte du réticule. */
        property real pulse: 1
        readonly property string snapKey: (root.aimX !== root.mouseX || root.aimY !== root.mouseY) ? Math.round(root.aimX) + "," + Math.round(root.aimY) : ""
        onSnapKeyChanged: if (snapKey !== "" && visible) pulseAnim.restart()
        NumberAnimation { id: pulseAnim; target: reticle; property: "pulse"; from: 0; to: 1; duration: 340; easing.type: Easing.OutCubic }
        Rectangle {
            width: 12 + 26 * reticle.pulse; height: width; radius: width / 2
            x: -width / 2; y: -height / 2
            color: "transparent"
            border.width: 1.5
            border.color: Dyn.primary
            opacity: reticle.pulse >= 1 ? 0 : (1 - reticle.pulse) * 0.85
        }
        Repeater {
            model: [[1, 0], [-1, 0], [0, 1], [0, -1]]
            delegate: Item {
                required property var modelData
                readonly property bool horiz: modelData[1] === 0
                readonly property real w: horiz ? reticle.arm : reticle.th
                readonly property real h: horiz ? reticle.th : reticle.arm
                readonly property real cx: modelData[0] * (reticle.gap + reticle.arm / 2)
                readonly property real cy: modelData[1] * (reticle.gap + reticle.arm / 2)
                Rectangle {   // liseré
                    x: parent.cx - parent.w / 2 - 1; y: parent.cy - parent.h / 2 - 1
                    width: parent.w + 2; height: parent.h + 2; radius: 1.5
                    color: Qt.rgba(0, 0, 0, 0.55)
                }
                Rectangle {
                    x: parent.cx - parent.w / 2; y: parent.cy - parent.h / 2
                    width: parent.w; height: parent.h; radius: 1
                    color: Dyn.primary
                }
            }
        }
        Rectangle { x: -2; y: -2; width: 4; height: 4; radius: 2; color: Qt.rgba(0, 0, 0, 0.55) }
        Rectangle { x: -1; y: -1; width: 2; height: 2; radius: 1; color: Dyn.primary }
    }

    // 4. Loupe : pixels réels sous le point visé, grossis ×zoom, sans lissage, avec une grille fine et le pixel visé encadré.
    //    En bas à droite du pointeur, de l'autre côté près des bords ; bord de verre ; apparition en fondu.
    //    Cachée pendant le premier tracé et pendant un déplacement du cadre, affichée pendant un redimensionnement.
    Item {
        id: loupe
        z: 6
        readonly property int zoom: 6
        readonly property int cells: 21                      // impair : une case centrale, exactement sur le pixel visé
        readonly property real d: zoom * cells
        readonly property real off: 26
        readonly property bool resizing: root.drag !== "" && root.drag !== "draw" && root.drag !== "move"
        readonly property real cx: resizing ? root.mouseX : root.aimX
        readonly property real cy: resizing ? root.mouseY : root.aimY
        readonly property bool wanted: root.sourceView !== null && root.hasPointer && (mouseArea.containsMouse || root.kbPointer)
            && !root.selecting && root.drag !== "move" && (resizing || mouseArea.zone === "")
        opacity: wanted ? 1 : 0
        scale: wanted ? 1 : 0.86
        visible: opacity > 0.01
        Behavior on opacity { NumberAnimation { duration: 130; easing.type: Easing.OutCubic } }
        Behavior on scale { NumberAnimation { duration: 160; easing.type: Easing.OutCubic } }
        width: d; height: d
        x: cx + off + d > root.width ? cx - off - d : cx + off
        y: cy + off + d > root.height ? cy - off - d : cy + off

        Rectangle {   // ombre douce
            anchors.fill: parent; anchors.margins: -4
            radius: width / 2
            color: Qt.rgba(0, 0, 0, 0.32)
        }
        ClippingRectangle {
            anchors.fill: parent
            radius: width / 2
            color: "black"
            ShaderEffectSource {
                anchors.fill: parent
                sourceItem: root.sourceView
                sourceRect: Qt.rect(Math.round(loupe.cx) - (loupe.cells - 1) / 2, Math.round(loupe.cy) - (loupe.cells - 1) / 2, loupe.cells, loupe.cells)
                smooth: false
                live: true
                hideSource: false
            }
            // Grille de pixels : traits à peine visibles entre les cases.
            Repeater {
                model: loupe.cells - 1
                delegate: Item {
                    required property int index
                    Rectangle { x: (index + 1) * loupe.zoom - 0.5; y: 0; width: 1; height: loupe.d; color: Qt.rgba(0.5, 0.5, 0.5, 0.20) }
                    Rectangle { y: (index + 1) * loupe.zoom - 0.5; x: 0; width: loupe.d; height: 1; color: Qt.rgba(0.5, 0.5, 0.5, 0.20) }
                }
            }
            // Pixel visé : case centrale cernée d'un trait sombre puis de l'accent.
            Rectangle {
                x: (loupe.cells - 1) / 2 * loupe.zoom - 1; y: x
                width: loupe.zoom + 2; height: width
                color: "transparent"
                border.width: 2
                border.color: Qt.rgba(0, 0, 0, 0.65)
            }
            Rectangle {
                x: (loupe.cells - 1) / 2 * loupe.zoom; y: x
                width: loupe.zoom; height: width
                color: "transparent"
                border.width: 1
                border.color: Dyn.primary
            }
        }
        Rectangle {   // bord de verre : anneau fin clair + reflet spéculaire
            anchors.fill: parent
            radius: width / 2
            color: "transparent"
            border.width: 2
            border.color: Qt.rgba(1, 1, 1, 0.34)
            GlassRim { radius: parent.radius }
        }
        Rectangle {   // liseré d'accent intérieur
            anchors.fill: parent; anchors.margins: 2
            radius: width / 2
            color: "transparent"
            border.width: 1
            border.color: Qt.alpha(Dyn.primary, 0.75)
        }
    }

    // 5. Souris
    MouseArea {
        id: mouseArea
        anchors.fill: parent
        z: 3
        hoverEnabled: true
        /** Poignée ou intérieur du cadre sous le pointeur (geste en cours prioritaire). */
        readonly property string zone: root.drag !== "" && root.drag !== "draw" ? root.drag
            : (root.selecting ? "" : root.handleAt(root.mouseX, root.mouseY))

        cursorShape: zone === "move" ? Qt.SizeAllCursor
            : (zone === "tl" || zone === "br") ? Qt.SizeFDiagCursor
            : (zone === "tr" || zone === "bl") ? Qt.SizeBDiagCursor
            : (zone === "t" || zone === "b") ? Qt.SizeVerCursor
            : (zone === "l" || zone === "r") ? Qt.SizeHorCursor
            : Qt.BlankCursor

        onPressed: (mouse) => {
            root.snapOff = !!(mouse.modifiers & Qt.AltModifier);
            root.kbPointer = false;
            root.mouseX = mouse.x; root.mouseY = mouse.y; root.hasPointer = true;
            const h = root.handleAt(mouse.x, mouse.y);
            if (h === "move") {
                root.drag = "move";
                root.grabDX = mouse.x - root.selectionX;
                root.grabDY = mouse.y - root.selectionY;
            } else if (h !== "") {
                root.drag = h;
                root.startRect = { x: root.selectionX, y: root.selectionY, w: root.selectionWidth, h: root.selectionHeight };
            } else {
                root.beginDraw(root.aimX, root.aimY);
            }
        }

        onPositionChanged: (mouse) => {
            root.snapOff = !!(mouse.modifiers & Qt.AltModifier);
            root.kbPointer = false;
            root.mouseX = mouse.x; root.mouseY = mouse.y; root.hasPointer = true;
            if (!pressed) return;
            if (root.drag === "draw") root.updateDraw(root.aimX, root.aimY);
            else if (root.drag === "move") root.applyMove(mouse.x, mouse.y);
            else if (root.drag !== "") root.applyResize(root.drag, mouse.x, mouse.y);
        }

        onReleased: {
            if (root.drag === "draw") root.endDraw();
            else root.drag = "";
        }

        onDoubleClicked: (mouse) => {
            if (root.editing && root.handleAt(mouse.x, mouse.y) === "move") root.confirm();
        }
    }
}
