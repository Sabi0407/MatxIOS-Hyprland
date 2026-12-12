import QtQuick
import "../Singletons"

/**
 * Barre de progression en onde (Material 3 Expressive) : la partie faite ondule et avance, la piste reste droite,
 * avec une petite coupure avant la tête et un point à l'extrémité. À l'arrêt (pause, erreur) l'onde s'aplatit.
 * À n'afficher qu'en style Material (`visible: Ui.material`) ; le style classique garde sa barre droite.
 */
Canvas {
    id: wb

    property real s: 1
    /** Avancement, de 0 à 1. */
    property real value: 0
    property color fill: Theme.vermLit
    property color track: Ui.trackColor
    /** Onde qui avance ; sinon elle s'aplatit. */
    property bool flowing: true
    /** Faux : l'onde garde sa forme mais n'avance pas (pas d'animation continue). */
    property bool animated: true

    readonly property real thick: 3.4 * s
    property real amp: flowing ? 1.9 * s : 0
    property real phase: 0

    implicitHeight: 10 * s
    Behavior on amp { NumberAnimation { duration: Motion.morph; easing.type: Easing.OutCubic } }
    Behavior on value { NumberAnimation { duration: Motion.standard } }
    NumberAnimation on phase {
        running: wb.flowing && wb.animated && wb.visible && wb.width > 0
        from: 0
        to: 2 * Math.PI
        duration: Math.round(1300 / Math.max(0.4, Motion.mult))
        loops: Animation.Infinite
    }
    onPhaseChanged: requestPaint()
    onAmpChanged: requestPaint()
    onValueChanged: requestPaint()
    onFillChanged: requestPaint()
    onTrackChanged: requestPaint()
    onWidthChanged: requestPaint()
    onHeightChanged: requestPaint()
    onVisibleChanged: if (visible) requestPaint()

    onPaint: {
        const ctx = getContext("2d");
        ctx.reset();
        if (width <= 0 || height <= 0)
            return;
        const mid = height / 2, r = thick / 2;
        const v = Math.max(0, Math.min(1, value));
        const x0 = r, x1 = width - r;
        const xh = x0 + (x1 - x0) * v;
        const gap = 4 * s;
        ctx.lineCap = "round";
        ctx.lineJoin = "round";
        ctx.lineWidth = thick;

        // piste restante : droite, après la coupure
        if (v < 0.985 && x1 - (xh + gap) > 0) {
            ctx.strokeStyle = track;
            ctx.beginPath();
            ctx.moveTo(xh + gap, mid);
            ctx.lineTo(x1, mid);
            ctx.stroke();
        }
        // point d'arrivée
        if (v < 0.985) {
            ctx.fillStyle = fill;
            ctx.beginPath();
            ctx.arc(x1, mid, 1.1 * s, 0, 2 * Math.PI);
            ctx.fill();
        }
        // partie faite : onde qui avance vers la droite
        if (xh > x0 + 0.5) {
            const k = 2 * Math.PI / (13 * s);
            ctx.strokeStyle = fill;
            ctx.beginPath();
            ctx.moveTo(x0, mid + amp * Math.sin(x0 * k - phase));
            for (let x = x0 + 1.5; x < xh; x += 1.5)
                ctx.lineTo(x, mid + amp * Math.sin(x * k - phase));
            ctx.lineTo(xh, mid + amp * Math.sin(xh * k - phase));
            ctx.stroke();
        }
    }
}
