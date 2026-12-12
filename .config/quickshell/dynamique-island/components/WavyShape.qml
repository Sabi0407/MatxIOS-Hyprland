import QtQuick
import "../Singletons"

/**
 * Forme d'île qui ondule (style Material) : rectangle arrondi PLEIN dont le bord rentre et sort le long de sa normale
 * selon une sinusoïde. `amp` (px) = amplitude ; à 0 la forme est exactement le rectangle arrondi normal, donc on
 * l'anime de/vers 0 pour passer en douceur de l'onde à la forme lisse (survol). L'onde ne reste jamais hors du
 * parent (le bord oscille entre 0 et 2 × amp vers l'intérieur). `animated` fait avancer l'onde ; sinon elle est figée
 * (aucun redessin en continu). À remplir le parent (`anchors.fill: parent`), derrière le contenu.
 */
Canvas {
    id: ws

    property real s: 1
    property real radius: 20
    property color fill: Theme.cardTop
    property real amp: 1.3
    property bool animated: false
    property real phase: 0

    antialiasing: true
    NumberAnimation on phase {
        running: ws.visible && ws.animated && ws.amp > 0.01
        from: 0
        to: 2 * Math.PI
        duration: Math.round(1600 / Math.max(0.4, Motion.mult))
        loops: Animation.Infinite
    }
    onPhaseChanged: if (visible) requestPaint()
    onAmpChanged: if (visible) requestPaint()
    onWidthChanged: if (visible) requestPaint()
    onHeightChanged: if (visible) requestPaint()
    onRadiusChanged: if (visible) requestPaint()
    onFillChanged: if (visible) requestPaint()
    onVisibleChanged: if (visible) requestPaint()

    onPaint: {
        const ctx = getContext("2d");
        ctx.reset();
        const x0 = 0, y0 = 0, x1 = width, y1 = height;
        if (x1 - x0 < 8 || y1 - y0 < 8)
            return;
        const rr = Math.max(1, Math.min(radius, (x1 - x0) / 2, (y1 - y0) / 2));
        const sT = (x1 - x0) - 2 * rr, sR = (y1 - y0) - 2 * rr, arc = Math.PI * rr / 2;
        const total = 2 * sT + 2 * sR + 4 * arc;
        // Point du contour à la distance d, avec sa normale sortante
        const pt = function (d) {
            let t;
            if (d < sT) return [x0 + rr + d, y0, 0, -1];
            d -= sT;
            if (d < arc) { t = -Math.PI / 2 + d / rr; return [x1 - rr + rr * Math.cos(t), y0 + rr + rr * Math.sin(t), Math.cos(t), Math.sin(t)]; }
            d -= arc;
            if (d < sR) return [x1, y0 + rr + d, 1, 0];
            d -= sR;
            if (d < arc) { t = d / rr; return [x1 - rr + rr * Math.cos(t), y1 - rr + rr * Math.sin(t), Math.cos(t), Math.sin(t)]; }
            d -= arc;
            if (d < sT) return [x1 - rr - d, y1, 0, 1];
            d -= sT;
            if (d < arc) { t = Math.PI / 2 + d / rr; return [x0 + rr + rr * Math.cos(t), y1 - rr + rr * Math.sin(t), Math.cos(t), Math.sin(t)]; }
            d -= arc;
            if (d < sR) return [x0, y1 - rr - d, -1, 0];
            d -= sR;
            t = Math.PI + d / rr;
            return [x0 + rr + rr * Math.cos(t), y0 + rr + rr * Math.sin(t), Math.cos(t), Math.sin(t)];
        };
        // Un nombre entier d'ondes sur tout le contour, pour que la boucle se referme sans à-coup
        const n = Math.max(6, Math.round(total / (32 * s)));
        const steps = Math.ceil(total / (2 * s));
        ctx.fillStyle = fill;
        ctx.beginPath();
        for (let i = 0; i <= steps; i++) {
            const d = total * i / steps;
            const p = pt(Math.min(d, total - 0.001));
            const off = amp * (1 + Math.sin(2 * Math.PI * n * d / total - phase));
            if (i === 0) ctx.moveTo(p[0] - p[2] * off, p[1] - p[3] * off);
            else ctx.lineTo(p[0] - p[2] * off, p[1] - p[3] * off);
        }
        ctx.closePath();
        ctx.fill();
    }
}
