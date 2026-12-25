import QtQuick
import "../Singletons"

/**
 * Contour d'île qui ondule légèrement (style Material), à la place d'un liseré lumineux : rectangle arrondi dont le tracé
 * est décalé le long de sa normale par une sinusoïde. `animated` fait avancer l'onde ; sinon elle reste figée (pas de
 * redessin continu). À remplir le parent (`anchors.fill: parent`) ; `radius` = rayon de l'île.
 */
Canvas {
    id: wo

    property real s: 1
    property real radius: 20
    property color tint: Theme.vermLit
    property real strokeWidth: 2
    property real amp: 1.3
    property bool animated: true
    property real phase: 0

    antialiasing: true
    NumberAnimation on phase {
        running: wo.visible && wo.animated
        from: 0
        to: 2 * Math.PI
        duration: Motion.ms(900)
        loops: Animation.Infinite
    }
    onPhaseChanged: if (visible) requestPaint()
    onWidthChanged: if (visible) requestPaint()
    onHeightChanged: if (visible) requestPaint()
    onRadiusChanged: if (visible) requestPaint()
    onTintChanged: if (visible) requestPaint()
    onVisibleChanged: if (visible) requestPaint()

    onPaint: {
        const ctx = getContext("2d");
        ctx.reset();
        const a = amp * s, lw = strokeWidth * s, m = a + lw / 2 + 0.5 * s;
        const x0 = m, y0 = m, x1 = width - m, y1 = height - m;
        if (x1 - x0 < 8 || y1 - y0 < 8)
            return;
        const rr = Math.max(1, Math.min(radius - m, (x1 - x0) / 2, (y1 - y0) / 2));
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
        const n = Math.max(6, Math.round(total / (24 * s)));
        const steps = Math.ceil(total / (3 * s));
        ctx.strokeStyle = tint;
        ctx.lineWidth = lw;
        ctx.lineJoin = "round";
        ctx.beginPath();
        for (let i = 0; i <= steps; i++) {
            const d = total * i / steps;
            const p = pt(Math.min(d, total - 0.001));
            const off = a * Math.sin(2 * Math.PI * n * d / total - phase);
            if (i === 0) ctx.moveTo(p[0] + p[2] * off, p[1] + p[3] * off);
            else ctx.lineTo(p[0] + p[2] * off, p[1] + p[3] * off);
        }
        ctx.closePath();
        ctx.stroke();
    }
}
