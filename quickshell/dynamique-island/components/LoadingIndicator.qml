import QtQuick
import "../Singletons"

/**
 * Indicateur d'attente M3 Expressive : une forme « cookie » qui tourne en changeant de nombre de lobes
 * (5 ↔ 7), à la place d'un cercle qui tourne. Verre liquide : même forme, plus douce. Ne dessine (30 i/s)
 * que tant qu'il est visible et `running`.
 */
Item {
    id: li

    property real size: 28
    property real s: 1
    property color color: Theme.vermLit
    property bool running: true
    property real t: 0

    implicitWidth: size * s
    implicitHeight: size * s
    width: implicitWidth
    height: implicitHeight

    Timer {
        interval: 33
        repeat: true
        running: li.running && li.visible
        onTriggered: { li.t = (li.t + 0.014 * (Flags.reduceMotion ? 0.4 : 1)) % 1; cv.requestPaint(); }
    }
    Canvas {
        id: cv
        anchors.fill: parent
        onWidthChanged: requestPaint()
        onPaint: {
            var ctx = getContext("2d");
            ctx.reset();
            var cx = width / 2, cy = height / 2, R = Math.min(width, height) / 2 * 0.86;
            // nombre de lobes qui oscille entre 5 et 7, amplitude qui respire
            var phase = li.t * 2 * Math.PI;
            var lobes = 6 + Math.sin(phase * 1.0);
            var amp = 0.13 + 0.05 * Math.sin(phase * 2);
            var rot = phase * 1.5;
            ctx.beginPath();
            for (var i = 0; i <= 72; i++) {
                var a = i / 72 * 2 * Math.PI;
                var r = R * (1 + amp * Math.cos(lobes * a + rot)) / (1 + amp);
                var x = cx + r * Math.cos(a), y = cy + r * Math.sin(a);
                if (i === 0) ctx.moveTo(x, y); else ctx.lineTo(x, y);
            }
            ctx.closePath();
            ctx.fillStyle = li.color;
            ctx.globalAlpha = Ui.liquid ? 0.85 : 1;
            ctx.fill();
        }
    }
}
