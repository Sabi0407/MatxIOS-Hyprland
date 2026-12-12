import QtQuick
import "../Singletons"

/**
 * Bord du verre liquide, sur TOUT le contour : l'épaisseur d'une vitre qui capte la lumière (le compositeur
 * ne permet pas de dévier ce qu'il y a derrière : c'est une approximation visuelle). De l'extérieur vers l'intérieur :
 *   1. un contour sombre très fin, qui détache la vitre d'un fond clair ;
 *   2. le liseré spéculaire : lumière venue du haut (tout le bord haut), accent plus dur sur les coins haut-gauche et bas-droite ;
 *   3. une bande intérieure lumineuse (biseau) qui s'estompe vers le bas et le centre, comme la lumière réfractée par le bord épais ;
 *   4. un fin halo, décalé d'un pixel.
 * À poser comme enfant d'un Rectangle arrondi ; invisible hors verre liquide. Se redessine seulement quand sa
 * taille, son rayon ou la palette changent.
 */
Canvas {
    id: rim

    property real radius: parent && parent.radius ? parent.radius : 0
    property real strokePx: 1.2
    property real strength: 1
    /** Épaisseur du biseau intérieur (facteur) : 0 = liseré seul. Les petites bulles le réduisent d'elles-mêmes (proportionnel à la plus petite dimension). */
    property real bevel: 1

    anchors.fill: parent
    visible: Ui.liquid && width > 8 && height > 8
    renderTarget: Canvas.FramebufferObject
    onWidthChanged: requestPaint()
    onHeightChanged: requestPaint()
    onRadiusChanged: requestPaint()
    onStrengthChanged: requestPaint()
    onBevelChanged: requestPaint()
    onVisibleChanged: if (visible) requestPaint()
    Connections {
        target: Ui
        function onSheenChanged() { rim.requestPaint(); }
        function onRimColorChanged() { rim.requestPaint(); }
    }

    function path(ctx, x, y, w, h, r) {
        r = Math.max(0, Math.min(r, w / 2, h / 2));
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
    }

    onPaint: {
        var ctx = getContext("2d");
        ctx.reset();
        var w = width, h = height, a = strength;
        var hi = Ui.rimColor;
        function c(al) { return Qt.rgba(hi.r, hi.g, hi.b, Math.max(0, Math.min(1, al * a))).toString(); }

        // 1. Contour extérieur sombre (1 px, discret) : définit la vitre sur un fond clair, invisible sur un fond sombre.
        ctx.lineWidth = 1;
        ctx.strokeStyle = Qt.rgba(0, 0, 0, Math.min(1, 0.11 * a)).toString();
        path(ctx, 0.5, 0.5, w - 1, h - 1, radius - 0.5);
        ctx.stroke();

        // 2. Liseré spéculaire, juste à l'intérieur du contour, en deux passes : la lumière vient du haut (bord haut éclairé sur
        //    toute sa longueur, même sur une forme large et basse), puis un accent en diagonale sur les coins haut-gauche et bas-droite.
        var o = 1;
        var p0 = o + strokePx / 2, pw = w - 2 * o - strokePx, ph = h - 2 * o - strokePx, pr = radius - o - strokePx / 2;
        var gv = ctx.createLinearGradient(0, 0, 0, h);
        gv.addColorStop(0.0, c(0.62));
        gv.addColorStop(0.22, c(0.26));
        gv.addColorStop(0.55, c(0.04));
        gv.addColorStop(1.0, c(0.22));
        ctx.lineWidth = strokePx;
        ctx.strokeStyle = gv;
        path(ctx, p0, p0, pw, ph, pr);
        ctx.stroke();
        var g = ctx.createLinearGradient(0, 0, w, h);
        g.addColorStop(0.0, c(0.55));
        g.addColorStop(0.2, c(0.0));
        g.addColorStop(0.8, c(0.0));
        g.addColorStop(1.0, c(0.40));
        ctx.strokeStyle = g;
        path(ctx, p0, p0, pw, ph, pr);
        ctx.stroke();

        // 3. Biseau : trois traits de plus en plus fins vers l'intérieur (chute progressive de la lumière), éclairés par le haut.
        var bw = Math.max(1.5, Math.min(4, Math.min(w, h) * 0.07)) * bevel;
        if (bw > 0.4) {
            var step = bw / 3, k = [0.40, 0.24, 0.11];
            for (var i = 0; i < 3; i++) {
                var inset = o + strokePx + i * step;
                var gb = ctx.createLinearGradient(0, 0, 0, h);
                gb.addColorStop(0.0, c(k[i]));
                gb.addColorStop(0.35, c(k[i] * 0.12));
                gb.addColorStop(0.7, c(0.0));
                gb.addColorStop(1.0, c(k[i] * 0.45));
                ctx.lineWidth = step + 0.4;
                ctx.strokeStyle = gb;
                path(ctx, inset + step / 2, inset + step / 2, w - 2 * inset - step, h - 2 * inset - step, radius - inset - step / 2);
                ctx.stroke();
            }
        }

        // 4. Halo intérieur très doux, du haut vers le bas.
        var hs = o + strokePx + bw + 0.5;
        var g2 = ctx.createLinearGradient(0, 0, 0, h);
        g2.addColorStop(0.0, c(0.16));
        g2.addColorStop(0.35, c(0.0));
        g2.addColorStop(1.0, c(0.06));
        ctx.lineWidth = 1;
        ctx.strokeStyle = g2;
        path(ctx, hs, hs, w - 2 * hs, h - 2 * hs, radius - hs);
        ctx.stroke();
    }
}
