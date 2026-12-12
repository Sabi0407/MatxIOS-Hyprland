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

    /**
     * 1 when the popup should dock flush to the screen top like the strip bar
     * (squared top corners); 0 for the rounded island capsule. Mirrors the
     * pill's own top-flat rule so the OSD keeps each display mode's silhouette.
     */
    property real topFlat: 0
    Behavior on topFlat { NumberAnimation { duration: Motion.morph; easing.type: Motion.easeMorph; easing.bezierCurve: Motion.morphCurve } }

    readonly property bool active: osd.flashing

    /** Taille de la pilule en dessous : la capsule ne doit jamais être plus
     *  petite, sinon l'heure dépasse sur les côtés pendant l'OSD. */
    property real coverW: 0
    property real coverH: 0
    width: Math.max(osd.desiredW, coverW)
    height: Math.max(osd.desiredH, coverH)
    Behavior on width { NumberAnimation { duration: Motion.morph; easing.type: Motion.easeMorph; easing.bezierCurve: Motion.morphCurve } }
    Behavior on height { NumberAnimation { duration: Motion.morph; easing.type: Motion.easeMorph; easing.bezierCurve: Motion.morphCurve } }

    opacity: active ? 1 : 0
    visible: opacity > 0.01
    Behavior on opacity { NumberAnimation { duration: active ? Motion.fast : 220; easing.type: Easing.OutCubic } }

    transformOrigin: Item.Top
    scale: active ? 1 : 0.68
    Behavior on scale {
        NumberAnimation {
            duration: active ? Motion.standard : Motion.fast
            easing.type: active ? Easing.OutCubic : Easing.InCubic
        }
    }

    Rectangle {
        id: capsule
        anchors.fill: parent
        radius: Ui.shape(22) * s
        topLeftRadius: 22 * s * (1 - topFlat)
        topRightRadius: 22 * s * (1 - topFlat)
        border.width: 1
        border.color: Ui.flat || Ui.liquid ? ("transparent") : (Theme.border)
        GlassRim { visible: Ui.liquid && !capsule.hideBehind && width > 8 && height > 8 }
        // Bureau : la capsule recouvre exactement la pilule (heure) ; si l'effacement de l'île rate une fois, le verre
        // translucide laisserait voir l'heure derrière les points. Fond d'au moins 92 % pour ce seul OSD.
        readonly property bool hideBehind: osd.kind === "workspace" && !Ui.material
        gradient: Gradient {
            GradientStop { position: 0.0; color: capsule.hideBehind ? Qt.alpha(Theme.cardTop, Math.max(Ui.fillAlpha, 0.92)) : (Ui.liquid ? Ui.glassTop : Ui.fillTop) }
            GradientStop { position: 1.0; color: capsule.hideBehind ? Qt.alpha(Theme.cardBot, Math.max(Ui.fillAlpha, 0.92)) : (Ui.liquid ? Ui.glassBot : (Ui.flat ? Ui.fillTop : Ui.fillBot)) }
        }

        layer.enabled: true
        layer.effect: MultiEffect {
            shadowEnabled: true
            shadowColor: Qt.rgba(0, 0, 0, Theme.shadowOpacity)
            shadowBlur: 0.7
            shadowVerticalOffset: 3 * s
        }

        Rectangle {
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

    Osd {
        id: osd
        anchors.fill: parent
        anchors.topMargin: 12 * s
        anchors.leftMargin: 18 * s
        anchors.rightMargin: 18 * s
        anchors.bottomMargin: 12 * s
        s: popup.s
        screenName: popup.screenName
        suppressed: popup.suppressed
        expanded: popup.expanded
        hold: hover.hovered
    }
}
