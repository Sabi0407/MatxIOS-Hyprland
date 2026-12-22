pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Effects
import "../Singletons"
import "../components"

/**
 * Standalone OSD overlay, fully decoupled from the pill. The pill never morphs
 * for volume/brightness/workspace flashes anymore; this capsule shows itself at
 * its final size, grows in from the screen top like a notch, holds for the
 * flash timeout, then shrinks away. Content stays at fixed geometry the whole
 * time, so the level bars never stretch with the transition.
 */
Item {
    id: popup

    property real s: 1
    property string screenName: ""
    property bool suppressed: false
    property bool expanded: false
    /** Barre : la capsule EST l'encoche (même couleur, mêmes raccords) et s'élargit depuis sa taille de repos. */
    property bool notch: false
    readonly property color notchColor: Ui.liquid ? Ui.glassTop : Qt.alpha(Theme.cardTop, Ui.material ? 1 : Ui.fillAlpha)

    /**
     * 1 when the popup should dock flush to the screen top like the strip bar
     * (squared top corners); 0 for the rounded island capsule. Mirrors the
     * pill's own top-flat rule so the OSD keeps each display mode's silhouette.
     */
    property real topFlat: 0
    Behavior on topFlat { NumberAnimation { duration: Motion.morph; easing.type: Motion.easeMorph; easing.bezierCurve: Motion.morphCurve } }

    /** Volume, micro et luminosité sortent en curseur vertical à gauche (SideLevel, Material ou verre liquide), pas ici. */
    readonly property bool sideKind: Flags.osdPlace === "vertical" && (osd.kind === "volume" || osd.kind === "brightness" || osd.kind === "mic")
    readonly property bool active: osd.flashing && !sideKind
    readonly property bool sideActive: osd.flashing && sideKind
    readonly property alias core: osd
    property bool sideHover: false

    /** Taille de la pilule en dessous : la capsule ne doit jamais être plus
     *  petite, sinon l'heure dépasse sur les côtés pendant l'OSD. */
    property real coverW: 0
    property real coverH: 0
    /** Arrondi de l'île au repos (hors Barre) : la capsule part exactement de sa forme. */
    property real restRadius: 19 * s
    /** Ordre voulu : la capsule prend la place de l'île (même taille), grandit, puis y revient avant de lui rendre la place. */
    property bool shown: false
    property bool grown: false
    /** Vrai le temps de l'échange île ↔ capsule : il doit être immédiat (aucun fondu croisé). */
    property bool swap: false
    function place(v) { swap = true; shown = v; Qt.callLater(() => popup.swap = false); }
    onActiveChanged: {
        if (active) { closeTimer.stop(); if (!shown) place(true); grown = true; }
        else { grown = false; closeTimer.restart(); }
    }
    Timer { id: closeTimer; interval: Motion.ms(260); onTriggered: popup.place(false) }

    width: grown ? Math.max(osd.desiredW, coverW) : coverW
    height: grown ? Math.max(osd.desiredH, coverH) : coverH
    Behavior on width { enabled: popup.shown; NumberAnimation { duration: popup.grown ? Motion.morph : Motion.ms(240); easing.type: Motion.easeMorph; easing.bezierCurve: Motion.morphCurve } }
    Behavior on height { enabled: popup.shown; NumberAnimation { duration: popup.grown ? Motion.morph : Motion.ms(240); easing.type: Motion.easeMorph; easing.bezierCurve: Motion.morphCurve } }

    opacity: shown ? 1 : 0
    visible: shown
    transformOrigin: Item.Top

    // Butée élastique : la capsule s'étire en largeur puis revient avec un rebond.
    property real stretch: 0
    transform: Scale { origin.x: popup.width / 2; origin.y: popup.height / 2; xScale: 1 + popup.stretch; yScale: 1 - popup.stretch * 0.5 }
    SequentialAnimation {
        id: bumpAnim
        NumberAnimation { target: popup; property: "stretch"; to: 0.07; duration: Motion.ms(110); easing.type: Easing.OutCubic }
        NumberAnimation { target: popup; property: "stretch"; to: 0; duration: Motion.ms(360); easing.type: Easing.OutBack; easing.overshoot: 3 }
    }

    Rectangle {
        id: capsule
        anchors.fill: parent
        radius: Math.min(height / 2, popup.notch ? 19 * s : popup.restRadius)
        topLeftRadius: popup.notch ? 0 : radius * (1 - topFlat)
        topRightRadius: popup.notch ? 0 : radius * (1 - topFlat)
        // Aucun contour, comme l'île.
        border.width: 0
        border.color: Ui.flat || Ui.liquid ? ("transparent") : (Theme.border)
        GlassRim { visible: Ui.liquid && !popup.notch && !capsule.hideBehind && width > 8 && height > 8 }
        // Bureau : la capsule recouvre exactement la pilule (heure) ; si l'effacement de l'île rate une fois, le verre
        // translucide laisserait voir l'heure derrière les points. Fond d'au moins 92 % pour ce seul OSD.
        readonly property bool hideBehind: osd.kind === "workspace" && !Ui.material
        gradient: Gradient {
            GradientStop { position: 0.0; color: popup.notch ? popup.notchColor : capsule.hideBehind ? Qt.alpha(Theme.cardTop, Math.max(Ui.fillAlpha, 0.92)) : (Ui.liquid ? Ui.glassTop : Qt.alpha(Theme.cardTop, Ui.material ? 1 : Ui.fillAlpha)) }
            GradientStop { position: 1.0; color: popup.notch ? popup.notchColor : capsule.hideBehind ? Qt.alpha(Theme.cardBot, Math.max(Ui.fillAlpha, 0.92)) : (Ui.liquid ? Ui.glassBot : Qt.alpha(Ui.flat ? Theme.cardTop : Theme.cardBot, Ui.material ? 1 : Ui.fillAlpha)) }
        }

        layer.enabled: true
        layer.effect: MultiEffect {
            shadowEnabled: true
            shadowColor: Qt.rgba(0, 0, 0, Theme.shadowOpacity)
            shadowBlur: 0.7
            shadowVerticalOffset: 3 * s
        }

        Rectangle {
            visible: !popup.notch
            anchors.top: parent.top
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.topMargin: 1
            anchors.leftMargin: parent.radius * 0.6
            anchors.rightMargin: parent.radius * 0.6
            height: 1
            color: Ui.flat ? ("transparent") : (Theme.sheen)
        }
    }

    Repeater {
        model: popup.notch ? [false, true] : []
        delegate: NotchEar {
            required property bool modelData
            rightSide: modelData
            r: 11 * popup.s
            x: modelData ? popup.width : -r
            y: 0
            fill: popup.notchColor
        }
    }

    // Souris dessus : la capsule reste ; molette = ±5 % (volume, micro,
    // luminosité). Les barres se glissent et l'icône du volume coupe le son
    // (Osd.qml). La zone d'entrée vient du masque de shell.qml.
    HoverHandler {
        id: hover
        enabled: popup.active
    }
    MouseArea {
        anchors.fill: parent
        enabled: popup.active
        acceptedButtons: Qt.NoButton
        onWheel: (wheel) => osd.nudge(wheel.angleDelta.y > 0 ? 1 : -1)
    }

    // Rien ne dépasse de la capsule pendant qu'elle rétrécit.
    Item {
        anchors.fill: parent
        clip: true

        Osd {
            id: osd
            anchors.fill: parent
            opacity: popup.grown ? 1 : 0
            // Léger retard à l'ouverture : l'ancien contenu (autre réglage) a fini de s'effacer avant qu'on le voie.
            Behavior on opacity { SequentialAnimation { PauseAnimation { duration: popup.grown ? Motion.ms(130) : 0 } NumberAnimation { duration: popup.grown ? Motion.ms(140) : Motion.ms(80) } } }
            anchors.topMargin: 12 * s
            anchors.leftMargin: 18 * s
            anchors.rightMargin: 18 * s
            anchors.bottomMargin: 12 * s
            s: popup.s
            screenName: popup.screenName
            suppressed: popup.suppressed
            expanded: popup.expanded
            hold: hover.hovered || popup.sideHover
            onBumped: if (!Flags.reduceMotion) bumpAnim.restart()
        }
    }
}
