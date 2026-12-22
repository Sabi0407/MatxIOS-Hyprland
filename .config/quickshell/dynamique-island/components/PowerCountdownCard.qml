import QtQuick
import "../Singletons"

/**
 * Compte à rebours avant extinction / redémarrage : petite capsule collée sous l'île, qui en « sort »
 * (elle grandit depuis son bord haut) au lieu d'une grande carte posée au milieu :
 *   anneau discret + secondes restantes, titre, heure de l'action au même format que l'horloge de l'île ;
 *   n'importe quelle touche ou un clic sur la capsule arrête tout (PowerCountdown.cancel).
 * Suit le style de l'île (Material ou verre liquide) via CardFrame.
 */
CardFrame {
    id: pc

    level: 2
    baseRadius: 16
    animateHeight: false
    width: Math.max(196 * s, row.implicitWidth + 28 * s)
    height: 46 * s

    /** Sort de l'île : part petite depuis le haut (transformOrigin du cadre) et s'ouvre avec un léger ressort. */
    scale: shown ? 1 : 0.55
    Behavior on scale { NumberAnimation { duration: Motion.medium1; easing.type: Easing.OutBack; easing.overshoot: 0.8 } }

    /** Heure de l'action, au format de l'horloge de l'île (24 h / 12 h, secondes). */
    readonly property string endText: Qt.formatTime(PowerCountdown.endsAt,
        (Flags.time12h ? "h:mm" : "HH:mm") + (Flags.clockSeconds ? ":ss" : "") + (Flags.time12h ? " AP" : ""))

    /** Les touches encore enfoncées au déclenchement (Super, Échap…) ne doivent pas annuler aussitôt. */
    property bool armedKeys: false
    Timer { id: arm; interval: 700; onTriggered: pc.armedKeys = true }
    onShownChanged: {
        pc.armedKeys = false;
        if (shown) { arm.restart(); pc.forceActiveFocus(); } else arm.stop();
    }

    focus: true
    Keys.onPressed: (e) => {
        if (!pc.shown) return;
        if (e.isAutoRepeat || !pc.armedKeys) { e.accepted = true; return; }
        PowerCountdown.cancel();
        e.accepted = true;
    }

    MouseArea {
        anchors.fill: parent
        cursorShape: Qt.PointingHandCursor
        onClicked: PowerCountdown.cancel()
    }

    Row {
        id: row
        anchors.centerIn: parent
        spacing: 11 * pc.s

        // Anneau qui se vide, secondes au centre
        Item {
            width: 28 * pc.s
            height: width
            anchors.verticalCenter: parent.verticalCenter

            Canvas {
                id: ring
                anchors.fill: parent
                readonly property real frac: PowerCountdown.total > 0 ? PowerCountdown.left / PowerCountdown.total : 0
                onFracChanged: requestPaint()
                onPaint: {
                    var c = getContext("2d");
                    c.reset();
                    var w = 2.4 * pc.s, r = width / 2 - w / 2 - 0.5;
                    c.lineWidth = w;
                    c.lineCap = "round";
                    c.strokeStyle = Qt.alpha(Theme.cream, 0.14);
                    c.beginPath(); c.arc(width / 2, height / 2, r, 0, Math.PI * 2); c.stroke();
                    if (frac <= 0.001) return;
                    c.strokeStyle = Theme.stateBad;
                    c.beginPath();
                    c.arc(width / 2, height / 2, r, -Math.PI / 2, -Math.PI / 2 + Math.PI * 2 * frac);
                    c.stroke();
                }
            }
            Text {
                anchors.centerIn: parent
                text: PowerCountdown.whole
                color: Theme.cream
                font.family: Theme.font
                font.pixelSize: 13 * pc.s
                font.weight: Font.DemiBold
                font.features: { "tnum": 1 }
                // petit « tic » à chaque seconde
                scale: 1
                onTextChanged: tick.restart()
                SequentialAnimation on scale {
                    id: tick
                    running: false
                    NumberAnimation { to: 1.12; duration: Motion.ms(70); easing.type: Easing.OutQuad }
                    NumberAnimation { to: 1.0; duration: Motion.ms(200); easing.type: Easing.OutCubic }
                }
            }
        }

        Column {
            anchors.verticalCenter: parent.verticalCenter
            spacing: 1 * pc.s
            Text {
                text: PowerCountdown.title
                color: Theme.cream
                font.family: Theme.font
                font.pixelSize: 12.5 * pc.s
                font.weight: Font.DemiBold
            }
            Text {
                text: pc.endText + " · une touche annule"
                color: Theme.subtle
                font.family: Theme.font
                font.pixelSize: 10 * pc.s
                font.features: { "tnum": 1 }
            }
        }
    }
}
