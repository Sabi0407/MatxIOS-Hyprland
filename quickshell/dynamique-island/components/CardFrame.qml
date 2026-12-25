import QtQuick
import QtQuick.Effects
import "../Singletons"

/**
 * Cadre commun des cartes qui flottent sous l'île (polkit, trousseau, clé USB,
 * mémo, presse-papier, capture, choix Jellyfin…). Une seule définition, trois modèles :
 *   Material       fond tonal par NIVEAU (`level`, élévation par la teinte), formes M3, ni liseré ni
 *                  reflet, ombre discrète ; apparition « emphasized » (courbe M3, fondu + zoom) ;
 *   Glass          verre de l'île (dégradé), liseré noir, au moins 60 % d'opacité pour rester lisible ;
 *   Verre liquide  même verre teinté par le haut du fond d'écran, liseré spéculaire sur tout le contour
 *                  (GlassRim), double ombre (ambiante + portée) dont l'angle suit la place sur l'écran,
 *                  apparition à ressort.
 * Les cartes posent seulement `shown`, `width` et `height`.
 * `dialog: true` : boîte de dialogue M3 (coins 28, niveau 3). `chrome: false` : carte intégrée à une
 * fenêtre — ni fond, ni ombre, ni animation.
 */
Rectangle {
    id: card

    property real s: 1
    property bool shown: false
    property bool chrome: true
    /** Niveau d'élévation tonal en Material (0 à 5). */
    property int level: 1
    property bool dialog: false
    /** Rayon de base avant échelle de forme M3 (Ui.shape) et échelle `s`. */
    property real baseRadius: dialog ? 28 : 20
    property bool animateHeight: true

    // Échelle d'apparition : un ressort réel en verre liquide, une courbe M3 sinon (les deux suivent `shown`).
    readonly property real scTarget: shown ? 1 : (Ui.material ? 0.92 : 0.9)
    property real scSpring: scTarget
    property real scEase: scTarget
    Behavior on scSpring { enabled: Motion.springs; SpringAnimation { spring: Motion.springK; damping: Motion.springDamp; epsilon: 0.002 } }
    Behavior on scEase {
        NumberAnimation {
            duration: Ui.material ? Motion.medium1 : Motion.fast
            easing.type: Ui.material ? Easing.BezierSpline : Motion.easeStandard
            easing.bezierCurve: Motion.curveEmphasized
        }
    }

    visible: chrome ? opacity > 0.01 : true
    opacity: chrome ? (shown ? 1 : 0) : 1
    scale: chrome ? (Ui.liquid && Motion.springs ? scSpring : scEase) : 1
    transformOrigin: Item.Top
    radius: chrome ? Ui.shape(baseRadius) * s : 0
    color: "transparent"
    border.width: chrome && !Ui.flat ? 1.5 : 0
    // En verre liquide le contour est dessiné par GlassRim ; le liseré noir/clair du Rectangle disparaît.
    border.color: Ui.liquid ? "transparent" : Ui.edge

    GlassRim { visible: Ui.liquid && card.chrome && width > 8 && height > 8 }

    gradient: chrome ? frameFill : null
    Gradient {
        id: frameFill
        GradientStop {
            position: 0.0
            color: Ui.material ? Ui.elev(Math.max(card.level, card.dialog ? 3 : 0)) : Ui.cardGlassTop
        }
        GradientStop {
            position: 1.0
            color: Ui.material ? Ui.elev(Math.max(card.level, card.dialog ? 3 : 0)) : Ui.cardGlassBot
        }
    }

    /** Lumière du haut de l'écran : la carte projette son ombre du côté opposé à sa place (-1 gauche … 1 droite). */
    readonly property real side: card.parent ? Ui.lightSide(card.x + card.width / 2, card.parent.width) : 0

    // Ombre portée (ambiante, large) — plus légère en Material (voir Theme.shadowOpacity).
    RectangularShadow {
        visible: card.chrome
        z: -2
        anchors.fill: parent
        radius: parent.radius
        offset: Qt.vector2d(-3 * card.side * card.s * (Ui.liquid ? 1 : 0), (Ui.liquid ? 9 : 6) * card.s)
        blur: (Ui.liquid ? 30 : 22) * card.s
        color: Qt.rgba(0, 0, 0, Theme.shadowOpacity * (Ui.liquid ? 0.8 : 1))
    }
    // Ombre de contact (verre liquide) : petite, serrée, qui pose la vitre.
    RectangularShadow {
        visible: card.chrome && Ui.liquid
        z: -1
        anchors.fill: parent
        radius: parent.radius
        offset: Qt.vector2d(-1 * card.side * card.s, 2 * card.s)
        blur: 8 * card.s
        color: Qt.rgba(0, 0, 0, Theme.shadowOpacity * 0.55)
    }

    Behavior on opacity {
        enabled: card.chrome
        NumberAnimation {
            duration: Ui.material ? Motion.short4 : Motion.fast
            easing.type: Ui.material ? Easing.BezierSpline : Easing.OutQuad
            easing.bezierCurve: Motion.curveEmphasized
        }
    }
    Behavior on height {
        enabled: card.chrome && card.animateHeight
        NumberAnimation {
            duration: Ui.material ? Motion.medium2 : (Ui.liquid ? Motion.medium1 : Motion.fast)
            easing.type: Ui.material ? Easing.BezierSpline : (Ui.liquid && Motion.springs ? Easing.OutBack : Motion.easeStandard)
            easing.bezierCurve: Motion.curveEmphasized
            easing.overshoot: 0.9
        }
    }
}
