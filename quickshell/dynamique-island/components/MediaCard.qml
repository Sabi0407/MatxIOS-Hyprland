import QtQuick
import QtQuick.Effects
import QtQuick.Shapes
import Quickshell
import Quickshell.Io
import Quickshell.Networking
import Quickshell.Services.Mpris
import "../Singletons"

Rectangle {
    id: mc
    /** L'île (Pill) : donnée par chaque utilisation (host: pill). */
    property var host: null
    property var bubble: null
    property var peekTimer: null
    readonly property bool hoverOn: mediaCardHover.hovered
    width: 320 * host.s
    height: mediaCardContent.implicitHeight + 24 * host.s
    radius: Ui.shape(20) * host.s
    x: bubble.anchorX - width
    y: host.belowY(10 * host.s, height)
    visible: opacity > 0.01
    opacity: (host.mediaCardOpen && bubble.shown) ? 1 : 0
    // Ouverture « morphing » : la carte jaillit de la pastille (coin
    // haut droit, contre elle) avec un léger rebond.
    scale: (host.mediaCardOpen && bubble.shown) ? 1 : 0.1
    transformOrigin: Item.TopRight
    Behavior on opacity { NumberAnimation { duration: Motion.fast } }
    Behavior on scale { NumberAnimation { duration: Motion.morph; easing.type: Easing.OutBack; easing.overshoot: 1.35 } }
    HoverHandler {
        id: mediaCardHover
        margin: 6 * host.s
        enabled: host.mediaCardOpen
        onHoveredChanged: mc.peekTimer.restart()
    }
    // Même verre que la carte Wi-Fi : liseré de l'île + reflet haut (plus de contour teinté par la pochette).
    border.width: 1.5
    border.color: Ui.liquid ? "transparent" : Ui.edge
    GlassRim {}
    gradient: Gradient {
        GradientStop { position: 0.0; color: Ui.liquid ? Ui.cardGlassTop : (Ui.flat ? (Qt.alpha(Theme.cardTop, Ui.material ? 1 : Ui.fillAlpha)) : (Qt.alpha(Theme.cardTop, Ui.material ? 1 : Ui.fillAlpha))) }
        GradientStop { position: 1.0; color: Ui.liquid ? Ui.cardGlassBot : (Ui.flat ? (Qt.alpha(Theme.cardTop, Ui.material ? 1 : Ui.fillAlpha)) : (Qt.alpha(Theme.cardBot, Ui.material ? 1 : Ui.fillAlpha))) }
    }

    Column {
        id: mediaCardContent
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.top: parent.top
        anchors.margins: 12 * host.s

        /** Lecteur de la carte média : grande pochette (rien d'autre
         *  à partager la carte avec elle), donc elle respire. */
        MediaPanel {
            host: mc.host
            width: parent.width
            panelHeight: 190 * host.s
            panelRadius: 8 * host.s
            activeCard: host.mediaCardOpen
            showVinyl: true
        }
        // Jellyfin seul (rien en MPRIS) : la carte large, affichage seul.
        MediaCardWide {
            host: mc.host
            width: parent.width
            height: host.jellyOnly ? 136 * host.s : 0
            visible: host.jellyOnly
            remainMinutes: false
        }
    }

    /** Progression de la lecture le long du contour de la carte, même dessin que
     *  [[mediaRing]] : l'arc part du milieu du haut et s'étend des deux côtés
     *  vers le milieu du bas (le trou se referme en fin de lecture). Absent
     *  pour un direct ou une durée inconnue. */
    Canvas {
        id: mediaCardRing
        anchors.fill: parent
        visible: mc.visible && !Players.live && Players.lengthSec > 0
        antialiasing: true
        readonly property real frac: Players.lengthSec > 0 ? Math.max(0, Math.min(1, Players.livePos / Players.lengthSec)) : 0
        readonly property color ringColor: !Players.playing ? Theme.subtle : (Ui.material ? Theme.vermLit : host.mediaTint)
        onFracChanged: requestPaint()
        onRingColorChanged: requestPaint()
        onWidthChanged: requestPaint()
        onHeightChanged: requestPaint()
        onVisibleChanged: if (visible) requestPaint()
        Component.onCompleted: requestPaint()
        onPaint: {
            const ctx = getContext("2d");
            ctx.reset();
            if (frac < 0.005 || width < 10 || height < 10)
                return;
            const inset = 0.75;
            const w = width - 2 * inset;
            const h = height - 2 * inset;
            const r = Math.max(1, Math.min(mc.radius - inset, w / 2, h / 2));
            const q = Math.PI * r / 2;
            const tw = (w - 2 * r) / 2;
            const sh = h - 2 * r;
            const bw = w - 2 * r;
            // Segments du contour depuis le milieu du haut, dans le sens horaire.
            const L = [tw, q, sh, q, bw, q, sh, q, tw];
            const P = 2 * tw + 2 * q * 2 + 2 * sh + bw;
            const pt = function (d) {
                let d2 = ((d % P) + P) % P;
                let i = 0;
                while (i < 8 && d2 > L[i]) { d2 -= L[i]; i++; }
                let x, y, a;
                switch (i) {
                case 0: x = w / 2 + d2; y = 0; break;
                case 1: a = -Math.PI / 2 + d2 / r; x = w - r + r * Math.cos(a); y = r + r * Math.sin(a); break;
                case 2: x = w; y = r + d2; break;
                case 3: a = d2 / r; x = w - r + r * Math.cos(a); y = h - r + r * Math.sin(a); break;
                case 4: x = w - r - d2; y = h; break;
                case 5: a = Math.PI / 2 + d2 / r; x = r + r * Math.cos(a); y = h - r + r * Math.sin(a); break;
                case 6: x = 0; y = h - r - d2; break;
                case 7: a = Math.PI + d2 / r; x = r + r * Math.cos(a); y = r + r * Math.sin(a); break;
                default: x = r + d2; y = 0;
                }
                return [x + inset, y + inset];
            };
            const span = P * frac;
            const steps = Math.max(8, Math.ceil(span / 3));
            ctx.lineCap = "round";
            ctx.lineJoin = "round";
            ctx.lineWidth = (Ui.material ? 2.2 : 1.9) * host.s;
            ctx.strokeStyle = ringColor;
            ctx.beginPath();
            for (let k = 0; k <= steps; k++) {
                const p = pt(-span / 2 + span * k / steps);
                if (k === 0) ctx.moveTo(p[0], p[1]);
                else ctx.lineTo(p[0], p[1]);
            }
            ctx.stroke();
        }
    }
}

