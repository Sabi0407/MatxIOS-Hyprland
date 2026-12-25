import QtQuick

// Liseré spéculaire du verre liquide : lumière dure en haut à gauche, qui s'éteint au milieu et revient plus douce
// en bas à droite (même principe que GlassRim de l'île).
Canvas {
    id: rim
    property real radius: 24
    property real strokePx: 1.3
    renderTarget: Canvas.FramebufferObject
    onWidthChanged: requestPaint()
    onHeightChanged: requestPaint()
    onRadiusChanged: requestPaint()
    onPaint: {
        var ctx = getContext("2d");
        ctx.reset();
        var s = strokePx / 2, x = s, y = s, w = width - strokePx, h = height - strokePx;
        var r = Math.max(0, Math.min(radius - s, w / 2, h / 2));
        ctx.beginPath();
        ctx.moveTo(x + r, y);
        ctx.lineTo(x + w - r, y);
        ctx.arcTo(x + w, y, x + w, y + r, r);
        ctx.lineTo(x + w, y + h - r);
        ctx.arcTo(x + w, y + h, x + w - r, y + h, r);
        ctx.lineTo(x + r, y + h);
        ctx.arcTo(x, y + h, x, y + h - r, r);
        ctx.lineTo(x, y + r);
        ctx.arcTo(x, y, x + r, y, r);
        ctx.closePath();
        var g = ctx.createLinearGradient(0, 0, width, height);
        g.addColorStop(0, "rgba(255,255,255,0.70)");
        g.addColorStop(0.32, "rgba(255,255,255,0.10)");
        g.addColorStop(0.68, "rgba(255,255,255,0.07)");
        g.addColorStop(1, "rgba(255,255,255,0.34)");
        ctx.lineWidth = strokePx;
        ctx.strokeStyle = g;
        ctx.stroke();
    }
}
