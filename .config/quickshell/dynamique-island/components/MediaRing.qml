import QtQuick
import QtQuick.Effects
import QtQuick.Shapes
import Quickshell
import Quickshell.Io
import Quickshell.Networking
import Quickshell.Services.Mpris
import "../Singletons"

/**
 * Anneau d'avancement de la lecture autour de la pilule média (même
 * principe que batteryRing autour de la bulle wifi) : piste fine + arc
 * rempli du haut jusqu'à la position courante. Absent pour un direct ou
 * une durée inconnue. Material : l'anneau entier ondule tant que ça joue (onde
 * qui avance, ~15 i/s) et redevient un cercle lisse en pause. Pas de MouseArea : le survol reste à la pilule.
 */
Canvas {
    id: mr
    /** L'île (Pill) : donnée par chaque utilisation (host: pill). */
    property var host: null
    property var bubble: null
    z: 2
    visible: host.osdFade > 0.6 && bubble.shown && bubble.pop > 0.9 && bubble.width <= bubble.discD + 3 && !Players.live && Players.lengthSec > 0 && !host.fullscreenMon
    x: bubble.x + bubble.width - bubble.discD / 2 - width / 2
    y: bubble.y + bubble.height / 2 - height / 2
    readonly property real ringR: bubble.bubR + 1.5 + 0.7 * host.s
    readonly property real frac: Players.lengthSec > 0 ? Math.max(0, Math.min(1, Players.livePos / Players.lengthSec)) : 0
    readonly property color ringColor: !Players.playing ? Theme.subtle : host.mediaAccent
    /** Lecture : l'anneau ENTIER (piste + arc) ondule et l'onde avance ; pause : cercle parfaitement lisse. Indépendant du réglage « Formes ondulées » (qui concerne l'île et ses bulles) : seul le style Material compte. */
    property real amp: Ui.material && Players.playing && Flags.mainDisplay !== "minimal" ? 1.3 * host.s : 0   // Bubble : anneau lisse
    Behavior on amp { NumberAnimation { duration: Motion.morph; easing.type: Easing.OutCubic } }
    property real phase: 0
    /** ~15 images/s seulement tant que ça joue : l'anneau est minuscule, mais une animation continue à 60 i/s forcerait l'île à redessiner sans arrêt. */
    Connections {
        target: Beat
        enabled: mr.visible && mr.amp > 0.05
        function onTick() { mr.phase = (mr.phase + 0.11) % (2 * Math.PI); }
    }
    // Dessiné deux fois plus grand puis réduit de moitié : le trait fin reste lisse sur les écrans à l'échelle 1.
    width: Math.ceil(ringR + 3.5 * host.s) * 4
    height: width
    scale: 0.5
    antialiasing: true

    onAmpChanged: requestPaint()
    onPhaseChanged: requestPaint()
    onFracChanged: requestPaint()
    onRingRChanged: requestPaint()
    onRingColorChanged: requestPaint()
    onVisibleChanged: if (visible) requestPaint()
    Component.onCompleted: requestPaint()

    onPaint: {
        const ctx = getContext("2d");
        ctx.reset();
        ctx.scale(2, 2);
        const cx = width / 4;
        const cy = height / 4;
        ctx.lineCap = "round";
        ctx.lineJoin = "round";
        // Trace de a0 à a1 : cercle lisse, ou ondulé (9 lobes ancrés au haut de l'anneau, qui avancent avec la phase).
        const path = function (a0, a1) {
            if (amp < 0.05) { ctx.arc(cx, cy, ringR, a0, a1, false); return; }
            const steps = Math.max(8, Math.ceil((a1 - a0) / (Math.PI * 2) * 180));
            for (let i = 0; i <= steps; i++) {
                const a = a0 + (a1 - a0) * i / steps;
                const r = ringR + amp * (0.62 * Math.sin(4 * (a + Math.PI / 2) - phase) + 0.38 * Math.sin(7 * (a + Math.PI / 2) + 2 * phase));
                if (i === 0) ctx.moveTo(cx + r * Math.cos(a), cy + r * Math.sin(a));
                else ctx.lineTo(cx + r * Math.cos(a), cy + r * Math.sin(a));
            }
        };
        ctx.lineWidth = 2.4 * host.s;
        ctx.strokeStyle = Qt.rgba(0, 0, 0, 0.55);
        ctx.beginPath();
        ctx.arc(cx, cy, ringR, 0, Math.PI * 2, false);
        ctx.stroke();
        if (frac < 0.005)
            return;
        ctx.strokeStyle = ringColor;
        ctx.beginPath();
        // Dans les deux sens, comme l'anneau batterie : l'arc part du haut
        // et s'étend de chaque côté, le trou se referme en bas en fin de lecture.
        path(-Math.PI / 2 - Math.PI * frac, -Math.PI / 2 + Math.PI * frac);
        ctx.stroke();
    }
}

