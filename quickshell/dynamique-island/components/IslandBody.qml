import QtQuick
import QtQuick.Effects
import QtQuick.Shapes
import Quickshell
import Quickshell.Io
import Quickshell.Networking
import Quickshell.Services.Mpris
import "../Singletons"

Rectangle {
    id: bd
    /** L'île (Pill) : donnée par chaque utilisation (host: pill). */
    property var host: null
    anchors.fill: parent

    /**
     * The strip docks flush to the screen edge, so its top corners square
     * off against the edge while the bottom corners stay rounded.
     */
    property real topFlat: host.stripBar ? 1 : 0
    Behavior on topFlat { NumberAnimation { duration: Motion.morph; easing.type: Motion.easeMorph; easing.bezierCurve: Motion.morphCurve } }

    /** Bande au repos : pas de liseré ni de bout rond (plus de « cercle »), seulement le bas arrondi
     *  d'une encoche, comme chez ukishima. */
    readonly property bool notch: host.stripBar && host.mode === "rest"
    radius: host.morphRadius
    topLeftRadius: host.morphRadius * (1 - topFlat)
    topRightRadius: host.morphRadius * (1 - topFlat)
    bottomLeftRadius: notch ? Math.min(height / 2, 19 * host.s) : host.morphRadius
    bottomRightRadius: notch ? (host.netAttached ? 0 : Math.min(height / 2, 19 * host.s)) : host.morphRadius
    // Aucun contour autour de l'île (demandé le 13/12) : le bord droit se superposait au fond ondulé (WavyShape) et dessinait un liseré irrégulier.
    border.width: 0
    /**
     * Même effet verre que [[wifiCard]], suivant Ui.fillAlpha comme
     * elle : toute l'île se lit comme une seule famille "verre dépoli"
     * cohérente, réglable au même endroit (Interface > transparence).
     */
    /** Style Material : au repos la FORME de l'île ondule (bord qui rentre et sort), au repos comme au survol ; dès qu'elle
     *  s'ouvre (toast, carte, etc.), l'onde s'aplatit et on retrouve la forme lisse. Pas en Bande (collée au bord). */
    readonly property real waveAmp: Ui.wavy && !host.stripBar && !host.hidden && (host.mode === "rest" || host.mode === "hover") ? 1.4 * host.s : 0
    property real waveShown: waveAmp
    Behavior on waveShown { NumberAnimation { duration: Motion.fast; easing.type: Motion.easeStandard } }
    readonly property bool waving: waveShown > 0.02
    // Quand l'onde est active, c'est WavyShape (plus bas) qui peint le fond.
    color: "transparent"
    gradient: waving ? null : bodyGlass
    Gradient {
        id: bodyGlass
        GradientStop { position: 0.0; color: Ui.liquid ? Ui.glassTop : (Ui.flat ? (Qt.alpha(Theme.cardTop, Ui.material ? 1 : Ui.fillAlpha)) : (Qt.alpha(Theme.cardTop, Ui.material ? 1 : Ui.fillAlpha))) }
        GradientStop { position: 1.0; color: Ui.liquid ? Ui.glassBot : (Ui.flat ? (Qt.alpha(Theme.cardTop, Ui.material ? 1 : Ui.fillAlpha)) : (Qt.alpha(Theme.cardBot, Ui.material ? 1 : Ui.fillAlpha))) }
    }
    WavyShape {
        anchors.fill: parent
        visible: bd.waving
        s: host.s
        radius: bd.radius
        fill: Qt.alpha(Theme.cardTop, 1)
        amp: bd.waveShown
    }

    /**
     * The live drop shadow keeps an offscreen render of the whole body on
     * every monitor. Drag it off entirely while the pill is auto-hidden
     * off-screen (nobody sees the shadow there) — the layer's FBO and the
     * per-frame update only exist while the pill is actually visible.
     */
    // Débit soudé : une seule ombre pour toute la forme, dessinée par Pill.
    layer.enabled: !host.morphing && !host.hidden && !host.netAttached
    layer.effect: MultiEffect {
        shadowEnabled: true
        shadowColor: Qt.rgba(0, 0, 0, Ui.flat ? Theme.shadowOpacity * 0.9 : Theme.shadowOpacity)
        shadowBlur: Ui.flat ? 1.0 : 0.7
        shadowVerticalOffset: (Ui.flat ? 5 : 3) * host.s
    }

    Rectangle {
        anchors.top: parent.top
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.topMargin: 1
        anchors.leftMargin: bd.radius * 0.6
        anchors.rightMargin: bd.radius * 0.6
        height: 1
        color: Ui.flat ? ("transparent") : (Theme.sheen)
    }

}

