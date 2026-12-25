import QtQuick
import QtQuick.Effects
import QtQuick.Shapes
import Quickshell
import Quickshell.Io
import Quickshell.Networking
import Quickshell.Services.Mpris
import "../Singletons"

/**
 * Anneau de pourcentage de batterie autour de [[wifiBubble]], couleur
 * dynamique selon le palier (subtle >=30%, orange 15-29%, rouge
 * clignotant <=14%, flameGlow en charge) — même technique d'arc canvas
 * que les cadrans de [[SysmonSurface]]. Suit le rayon de hover de la
 * bulle pour toujours rester juste à l'extérieur du cercle, hover ou pas.
 * En charge, une comète tourne sur l'anneau pour montrer l'activité.
 */
Canvas {
    id: br
    /** L'île (Pill) : donnée par chaque utilisation (host: pill). */
    property var host: null
    property var bubble: null
    // Suit la bulle wifi : caché avec elle (pile dans l'île).
    visible: host.osdFade > 0.6 && Battery.present && !host.fullscreenMon && bubble.shown && bubble.pop > 0.9 && bubble.width <= bubble.discD + 3
    x: bubble.x + bubble.discD / 2 - width / 2
    y: bubble.y + bubble.height / 2 - height / 2
    readonly property real ringR: bubble.bubR + 1.5 + 0.7 * host.s
    readonly property color ringColor: Battery.charging ? Theme.stateGood
        : (Battery.pct <= 20 ? Theme.stateBad : Theme.vermLit)
    // Dessiné deux fois plus grand puis réduit de moitié : le trait fin reste lisse sur les écrans à l'échelle 1.
    width: Math.ceil(ringR + 3.5 * host.s) * 4
    height: width
    scale: 0.5
    antialiasing: true

    opacity: 1
    SequentialAnimation on opacity {
        running: Battery.critLevel && br.visible
        loops: Animation.Infinite
        NumberAnimation { from: 1.0; to: 0.35; duration: Motion.ms(650); easing.type: Easing.InOutSine }
        NumberAnimation { from: 0.35; to: 1.0; duration: Motion.ms(650); easing.type: Easing.InOutSine }
    }

    /** Position de la comète de charge (0..1) le long de la partie
     *  REMPLIE de l'anneau (du haut jusqu'au niveau de batterie), pas
     *  sur le cercle entier : elle montre que ce niveau-là se remplit. */
    property real chargeAngle: 0
    NumberAnimation on chargeAngle {
        // Seulement s'il est affiché : sinon le dessin était relancé à chaque image pendant toute la charge (24/12/2026).
        running: Battery.charging && br.visible
        loops: Animation.Infinite
        from: 0; to: 1
        duration: Motion.ms(1600)
    }
    onChargeAngleChanged: requestPaint()

    onRingRChanged: requestPaint()
    onRingColorChanged: requestPaint()
    Component.onCompleted: requestPaint()
    Connections {
        target: Battery
        function onPctChanged() { br.requestPaint() }
        function onChargingChanged() { br.requestPaint() }
    }
    /** Filet de sécurité : certains contrôleurs embarqués ne remontent une
     *  mise à jour UPower que toutes les quelques minutes en décharge (ils
     *  sont bien plus réactifs en charge), ce qui donne l'impression que
     *  "l'anneau se fige après débranchement". Un repaint périodique peu
     *  coûteux corrige ça sans dépendre de la fréquence réelle des
     *  remontées de ce matériel. */
    Timer {
        interval: 15000
        running: br.visible
        repeat: true
        onTriggered: br.requestPaint()
    }

    onPaint: {
        const ctx = getContext("2d");
        ctx.reset();
        ctx.scale(2, 2);
        const cx = width / 4;
        const cy = height / 4;
        ctx.lineCap = "round";
        ctx.lineWidth = 2.4 * host.s;
        ctx.strokeStyle = Qt.rgba(0, 0, 0, 0.55);
        ctx.beginPath();
        ctx.arc(cx, cy, ringR, 0, Math.PI * 2, false);
        ctx.stroke();
        const v = Math.max(0, Math.min(100, Battery.pct));
        const arcPath = function (a0, a1) { ctx.arc(cx, cy, ringR, a0, a1, false); };
        if (v > 0.5) {
            ctx.strokeStyle = ringColor;
            ctx.beginPath();
            // Remplissage dans les deux sens : l'arc part du haut et s'étend
            // de chaque côté (moitié de la charge à gauche, moitié à droite),
            // le trou se referme en bas à 100 %.
            const half = Math.PI * v / 100;
            const start = -Math.PI / 2;
            arcPath(start - half, start + half);
            ctx.stroke();
        }
        if (Battery.charging && v > 0.5) {
            // Comète sur l'arc rempli seulement : elle part de l'extrémité
            // gauche, traverse l'arc jusqu'à l'extrémité droite, puis recommence.
            const span = Math.PI * 2 * v / 100;
            const cometLen = Math.min(0.5, span * 0.35);
            const top = -Math.PI / 2 - span / 2;
            const head = top + cometLen + chargeAngle * Math.max(0, span - cometLen);
            ctx.strokeStyle = Theme.cream;
            ctx.beginPath();
            arcPath(head - cometLen, head);
            ctx.stroke();
        }
    }
}

