import QtQuick
import "Singletons"

// Apparition échelonnée d'un bloc (fondu + glissement + zoom) après `delay` ms, et sortie en cascade quand `leaving`
// passe à vrai (déverrouillage) après `leaveDelay` ms.
// `flyUp` : à la sortie, le bloc s'envole vers le haut au centre (targetX, targetY : là où se trouve l'île), rétrécit et s'efface,
// au lieu de simplement s'effacer sur place.
Item {
    id: r
    property int delay: 0
    property real fromY: 24
    property real fromScale: 1
    property int duration: 700
    property int curve: Easing.OutCubic
    property real overshoot: 1.2
    property bool leaving: false
    property int leaveDelay: 0
    property real p: 0
    property bool flyUp: false
    property real flyK: 0
    property real targetX: parent ? parent.width / 2 : 0
    property real targetY: 44
    // en vol, le bloc garde sa pleine présence (p ne redescend pas) : c'est flyK qui le déplace, le rétrécit et l'éteint
    readonly property real shownP: (flyUp && leaving) ? 1 : p
    default property alias content: holder.data

    opacity: Math.max(0, Math.min(1, shownP)) * (1 - Math.max(0, (flyK - 0.55) / 0.45))
    scale: (fromScale + (1 - fromScale) * shownP) * (1 - 0.88 * flyK)
    transform: Translate {
        x: r.flyK * (r.targetX - (r.x + r.width / 2))
        y: (1 - r.shownP) * r.fromY + r.flyK * (r.targetY - (r.y + r.height / 2))
    }

    Item { id: holder; anchors.fill: parent }

    SequentialAnimation {
        id: enter
        running: true
        PauseAnimation { duration: LockMotion.ms(r.delay) }
        NumberAnimation { target: r; property: "p"; from: 0; to: 1; duration: LockMotion.ms(r.duration); easing.type: r.curve; easing.overshoot: r.overshoot }
    }
    SequentialAnimation {
        id: leave
        PauseAnimation { duration: LockMotion.ms(r.leaveDelay) }
        NumberAnimation { target: r; property: "p"; to: 0; duration: LockMotion.ms(380); easing.type: Easing.InCubic }
    }
    SequentialAnimation {
        id: fly
        PauseAnimation { duration: LockMotion.ms(r.leaveDelay) }
        NumberAnimation { target: r; property: "flyK"; to: 1; duration: LockMotion.ms(470); easing.type: Easing.InOutCubic }
    }
    onLeavingChanged: if (leaving) { enter.stop(); if (flyUp) fly.start(); else leave.start(); }
}
