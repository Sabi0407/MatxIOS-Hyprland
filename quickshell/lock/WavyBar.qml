import QtQuick
import "Singletons"

// Curseur de progression ondulé (Material 3 expressif) : la partie lue est une vague qui avance tant que ça joue
// (elle s'aplatit en pause), le reste est une ligne droite, avec une poignée verticale. `progress` < 0 : durée
// inconnue, la vague occupe toute la largeur (animation d'attente).
Item {
    id: bar
    property real progress: 0
    property bool playing: true
    property color color: "white"
    property color trackColor: "#40ffffff"
    property real u: 1
    property real phase: 0
    property real amp: playing ? 3.2 * u : 0
    Behavior on amp { NumberAnimation { duration: LockMotion.ms(500); easing.type: Easing.InOutQuad } }
    Behavior on progress { NumberAnimation { duration: 900; easing.type: Easing.Linear } }

    NumberAnimation on phase { running: bar.visible && (bar.playing || bar.amp > 0.05); loops: Animation.Infinite; from: 0; to: Math.PI * 2; duration: LockMotion.loop(1500) }
    onPhaseChanged: cv.requestPaint()
    onAmpChanged: cv.requestPaint()
    onProgressChanged: cv.requestPaint()
    onColorChanged: cv.requestPaint()

    Canvas {
        id: cv
        anchors.fill: parent
        renderTarget: Canvas.FramebufferObject
        onWidthChanged: requestPaint()
        onPaint: {
            var c = getContext("2d");
            c.reset();
            var w = width, h = height, mid = h / 2, lw = 4 * bar.u, wl = 22 * bar.u;
            var known = bar.progress >= 0;
            var pw = known ? Math.max(lw, Math.min(w, w * bar.progress)) : w;
            c.lineCap = "round";
            c.lineJoin = "round";
            if (known && pw < w - lw * 2.5) {
                c.strokeStyle = bar.trackColor;
                c.lineWidth = lw;
                c.beginPath();
                c.moveTo(pw + lw * 1.8, mid);
                c.lineTo(w - lw / 2, mid);
                c.stroke();
            }
            c.strokeStyle = bar.color;
            c.lineWidth = lw;
            c.beginPath();
            var x0 = lw / 2, x1 = known ? pw - lw * 0.8 : w - lw / 2;
            for (var x = x0; x <= x1; x += 2) {
                var env = Math.min(1, (x - x0) / (wl * 0.5));          // la vague naît en douceur au départ
                var y = mid + bar.amp * env * Math.sin(2 * Math.PI * x / wl - bar.phase);
                if (x === x0) c.moveTo(x, y); else c.lineTo(x, y);
            }
            c.stroke();
            if (known) {                                                // poignée
                c.fillStyle = bar.color;
                var tw = 4 * bar.u, th = Math.min(h, 18 * bar.u), tx = Math.min(w - tw / 2, pw);
                c.beginPath();
                c.moveTo(tx - tw / 2 + tw / 2, mid - th / 2);
                c.arcTo(tx + tw / 2, mid - th / 2, tx + tw / 2, mid + th / 2, tw / 2);
                c.arcTo(tx + tw / 2, mid + th / 2, tx - tw / 2, mid + th / 2, tw / 2);
                c.arcTo(tx - tw / 2, mid + th / 2, tx - tw / 2, mid - th / 2, tw / 2);
                c.arcTo(tx - tw / 2, mid - th / 2, tx + tw / 2, mid - th / 2, tw / 2);
                c.closePath();
                c.fill();
            }
        }
    }
}
