import QtQuick
import "../Singletons"

/** Barre de niveau d'une case : piste discrète, partie remplie en accent, ou en rouge (`bad`). `frac` de 0 à 1 ; `busy` : durée inconnue, un trait passe. */
Rectangle {
    id: bar

    property real s: 1
    property real frac: 0
    property bool bad: false
    property bool busy: false

    height: 5 * s
    radius: height / 2
    color: Ui.trackColor
    clip: busy

    Rectangle {
        visible: !bar.busy && bar.frac > 0
        width: Math.max(height, bar.width * Math.min(1, bar.frac))
        height: parent.height
        radius: parent.radius
        color: bar.bad ? Theme.stateBad : Theme.vermLit
        Behavior on width { NumberAnimation { duration: Motion.standard; easing.type: Easing.OutCubic } }
        Behavior on color { ColorAnimation { duration: Motion.fast } }
    }
    Rectangle {
        id: pass
        visible: bar.busy
        width: bar.width * 0.35
        height: parent.height
        radius: parent.radius
        color: Theme.vermLit
        NumberAnimation on x {
            running: bar.busy
            loops: Animation.Infinite
            from: -pass.width
            to: bar.width
            duration: Motion.ms(1200)
            easing.type: Easing.InOutCubic
        }
    }
}
