import QtQuick
import "../Singletons"

/**
 * Courbe de débit lissée (une valeur par point, la plus récente à droite) : mini-courbe du haut de la carte Jellyfin
 * et graphique « Débit · 3 min ». Se remplit depuis la droite jusqu'à `window` points, puis défile. `peak` et `avg`
 * sont exposés pour les légendes.
 */
Canvas {
    id: sl

    property var pts: []
    property color lineColor: Theme.onGlow
    /** Nombre de points qui occupent toute la largeur. */
    property int window: 30
    property real lineWidth: 2
    property real fillAlpha: 0.22
    /** Marge verticale (px) au-dessus et au-dessous de la courbe. */
    property real pad: 0
    /** Plafond de l'échelle = pic × headroom (au moins 1). */
    property real headroom: 1.15
    property bool showAvg: false
    property bool showDot: false

    readonly property real peak: pts.length ? Math.max.apply(null, pts) : 0
    readonly property real avg: pts.length ? pts.reduce(function (a, b) { return a + b; }, 0) / pts.length : 0

    onPtsChanged: requestPaint()
    onLineColorChanged: requestPaint()
    onWidthChanged: requestPaint()
    onHeightChanged: requestPaint()

    onPaint: {
        var ctx = getContext("2d");
        ctx.reset();
        var p = sl.pts, n = p.length;
        if (n < 2) return;
        var w = width, h = height - 2 * sl.pad;
        var top = Math.max(1, sl.peak * sl.headroom);
        var step = w / (Math.max(n, sl.window) - 1);
        var x0 = w - (n - 1) * step;
        function Y(v) { return sl.pad + h - (v / top) * h; }
        if (sl.showAvg) {
            ctx.lineWidth = 1;
            ctx.strokeStyle = Qt.alpha(Theme.cream, 0.22);
            if (ctx.setLineDash) ctx.setLineDash([3, 4]);
            var ya = Math.round(Y(sl.avg)) + 0.5;
            ctx.beginPath(); ctx.moveTo(0, ya); ctx.lineTo(w, ya); ctx.stroke();
            if (ctx.setLineDash) ctx.setLineDash([]);
        }
        ctx.beginPath();
        ctx.moveTo(x0, Y(p[0]));
        for (var i = 1; i < n; i++) {
            var xa = x0 + (i - 1) * step, xb = x0 + i * step, xm = (xa + xb) / 2;
            ctx.bezierCurveTo(xm, Y(p[i - 1]), xm, Y(p[i]), xb, Y(p[i]));
        }
        ctx.lineWidth = sl.lineWidth;
        ctx.lineJoin = "round";
        ctx.lineCap = "round";
        ctx.strokeStyle = sl.lineColor;
        ctx.stroke();
        var xe = x0 + (n - 1) * step;
        ctx.lineTo(xe, height);
        ctx.lineTo(x0, height);
        ctx.closePath();
        var g = ctx.createLinearGradient(0, 0, 0, height);
        g.addColorStop(0, Qt.alpha(sl.lineColor, sl.fillAlpha));
        g.addColorStop(1, Qt.alpha(sl.lineColor, 0));
        ctx.fillStyle = g;
        ctx.fill();
        if (sl.showDot) {
            ctx.beginPath();
            ctx.arc(xe, Y(p[n - 1]), 3, 0, 2 * Math.PI);
            ctx.fillStyle = sl.lineColor;
            ctx.fill();
        }
    }
}
