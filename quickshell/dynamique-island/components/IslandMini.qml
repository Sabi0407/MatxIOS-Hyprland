import QtQuick
import "../Singletons"

/**
 * Dessin de l'île au repos, aux proportions RÉELLES de Pill.qml, pour l'aperçu et les miniatures de style des Réglages.
 *  - Complet (dynamicv2) et Bubble (minimal) : même pilule au repos (heure seule, 38 px de haut, coins ronds de 18 px, largeur =
 *    88 px, ou 160 px avec les secondes).
 *  - Bubble (minimal) a en plus ses bulles, comme la vraie île : une bulle Wi-Fi à droite (avec l'anneau de batterie s'il y a
 *    une batterie) et, quand un lecteur joue, une bulle média à gauche. Complet et Barre n'ont pas de bulles.
 *  - Barre (stripmin) : même hauteur (38 px) mais collée au bord de l'écran : coins du haut droits, largeur 160 px au repos
 *    (jamais pleine largeur), sans marge.
 * `unit` = échelle du dessin (1 = tailles réelles à l'échelle de l'interface ; ~0.5 pour une miniature).
 * Couleurs : celles de l'île (Ui.glassTop / glassBot / edge, Theme.cream).
 */
Item {
    id: mini

    property string face: "dynamicv2"
    property real unit: 1
    property string timeText: "12:34"
    /** Opacité du fond (réglage « Opacité » de l'île). */
    property real fill: 1
    readonly property bool bar: face === "stripmin"

    // Mêmes formules que Pill.qml : restMinW (88, ou 160 avec les secondes), contenu + 36 ; la barre : au moins 160, contenu + 2 × 20.
    readonly property real timeW: timeMetrics.advanceWidth
    readonly property real minW: (Flags.clockSeconds ? 160 : 88) * unit
    readonly property real pillW: bar ? Math.max(160 * unit, timeW + 40 * unit)
                                      : Math.max(minW, timeW + 36 * unit)
    readonly property real pillH: 38 * unit

    implicitWidth: pillW
    implicitHeight: pillH
    width: implicitWidth
    height: implicitHeight
    opacity: fill

    TextMetrics {
        id: timeMetrics
        text: mini.timeText
        font.family: Theme.font
        font.pixelSize: Math.max(6, 16 * mini.unit)
        font.weight: Font.DemiBold
        font.features: { "tnum": 1 }
    }

    Rectangle {
        anchors.fill: parent
        radius: Math.min(18 * mini.unit, height / 2)
        topLeftRadius: mini.bar ? 0 : radius
        topRightRadius: mini.bar ? 0 : radius
        gradient: Gradient {
            GradientStop { position: 0; color: Ui.glassTop }
            GradientStop { position: 1; color: Ui.glassBot }
        }
        border.width: Ui.flat ? 0 : Math.max(1, mini.unit)
        border.color: Ui.edge
    }
    Text {
        anchors.centerIn: parent
        text: mini.timeText
        color: Theme.cream
        font.family: Theme.font
        font.pixelSize: Math.max(6, 16 * mini.unit)
        font.weight: Font.DemiBold
        font.features: { "tnum": 1 }
    }

    // ── Bulles de la face Bubble (Pill.qml : wifiBubble à droite à +20 px, mediaBubble à gauche, rayon 12 px, 14 en verre liquide) ──
    readonly property bool bubbles: face === "minimal"
    readonly property real bubR: (Ui.liquid ? 14 : 12) * unit

    Rectangle {
        id: wifiB
        visible: mini.bubbles
        width: mini.bubR * 2
        height: width
        radius: mini.bubR
        x: mini.pillW + 20 * mini.unit
        y: (mini.pillH - height) / 2
        gradient: Gradient {
            GradientStop { position: 0; color: Ui.glassTop }
            GradientStop { position: 1; color: Ui.glassBot }
        }
        border.width: Ui.flat ? 0 : Math.max(1, 1.5 * mini.unit)
        border.color: Ui.edge
        WifiGlyph {
            anchors.centerIn: parent
            s: mini.unit * (Ui.liquid ? 1.17 : 1)
            level: 0.8
            on: true
            stroke: 1.7
        }
        // Anneau de batterie autour de la bulle Wi-Fi (s'il y a une batterie).
        Canvas {
            id: ring
            visible: Battery.present
            anchors.centerIn: parent
            readonly property real ringR: mini.bubR + (1.5 + 0.7) * mini.unit
            width: ringR * 2 + 7 * mini.unit
            height: width
            antialiasing: true
            readonly property color ringColor: Battery.charging ? Theme.flameGlow
                : (Battery.critLevel ? Theme.vermLit : (Battery.warnLevel ? Theme.flameGlow : Theme.subtle))
            onRingRChanged: requestPaint()
            onRingColorChanged: requestPaint()
            Component.onCompleted: requestPaint()
            Connections { target: Battery; function onPctChanged() { ring.requestPaint() } }
            onPaint: {
                var ctx = getContext("2d");
                ctx.clearRect(0, 0, width, height);
                ctx.lineWidth = 1.4 * mini.unit;
                ctx.lineCap = "round";
                ctx.strokeStyle = Qt.rgba(ringColor.r, ringColor.g, ringColor.b, 0.22);
                ctx.beginPath(); ctx.arc(width / 2, height / 2, ringR, 0, 2 * Math.PI); ctx.stroke();
                ctx.strokeStyle = ringColor;
                ctx.beginPath();
                ctx.arc(width / 2, height / 2, ringR, -Math.PI / 2, -Math.PI / 2 + 2 * Math.PI * Math.max(0.02, Battery.pct / 100));
                ctx.stroke();
            }
        }
    }

    Rectangle {
        id: mediaB
        visible: mini.bubbles && (Players.has || JellyNow.active)
        width: mini.bubR * 2
        height: width
        radius: mini.bubR
        x: -width - 20 * mini.unit
        y: (mini.pillH - height) / 2
        gradient: Gradient {
            GradientStop { position: 0; color: Ui.glassTop }
            GradientStop { position: 1; color: Ui.glassBot }
        }
        border.width: Ui.flat ? 0 : Math.max(1, 1.5 * mini.unit)
        border.color: Ui.edge
        GlyphIcon {
            anchors.centerIn: parent
            width: (Ui.liquid ? 18 : 16) * mini.unit
            height: width
            forceMaterial: true
            name: Players.has ? (Players.brand || "music") : "jellyfin"
            color: Theme.cream
            stroke: 2.2
        }
    }
}
