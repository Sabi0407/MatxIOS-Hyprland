// Enfoncement des boutons à la iOS (verre liquide) : le bouton rentre sous le doigt puis revient avec un petit rebond.
import QtQuick
import "../Singletons"

/** Dans un bouton : `transform: PressScale { item: bouton; pressed: zone.pressed }`. Ne touche pas à `scale`. */
Scale {
    id: press

    required property Item item
    property bool pressed: false
    /** Part retirée à la taille quand on appuie. */
    property real depth: 0.07
    property real k: 1

    origin.x: item.width / 2
    origin.y: item.height / 2
    xScale: k
    yScale: k

    readonly property Animation down: NumberAnimation {
        target: press; property: "k"; to: 1 - press.depth
        duration: Motion.ms(90); easing.type: Easing.OutCubic
    }
    // Même un toucher très bref montre le creux avant de remonter.
    readonly property Animation up: SequentialAnimation {
        NumberAnimation { target: press; property: "k"; to: 1 - press.depth; duration: Motion.ms(60) }
        NumberAnimation { target: press; property: "k"; to: 1; duration: Motion.ms(340); easing.type: Easing.OutBack; easing.overshoot: 3 }
    }

    onPressedChanged: {
        if (pressed) {
            if (!Ui.liquid || Flags.reduceMotion) return;
            up.stop();
            down.restart();
        } else if (down.running || k < 1) {
            down.stop();
            up.restart();
        }
    }
}
