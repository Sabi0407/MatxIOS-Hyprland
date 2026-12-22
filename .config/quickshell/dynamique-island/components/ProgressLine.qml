import QtQuick
import "../Singletons"

/** Fine ligne de progression des transferts. `frac` = 0..1 (une valeur négative masque la ligne). */
Item {
    id: pl

    property real s: 1
    property real frac: -1
    property color tint: Theme.vermLit
    property color track: Qt.alpha(Theme.cream, 0.16)
    property real thickness: 2 * s

    readonly property real done: Math.max(0, Math.min(1, frac)) * width
    implicitHeight: thickness
    height: implicitHeight
    visible: frac >= 0
    clip: false

    // Partie restante : ligne droite pâle
    Rectangle {
        anchors.verticalCenter: parent.verticalCenter
        x: pl.done
        width: Math.max(0, pl.width - pl.done)
        height: pl.thickness
        radius: height / 2
        color: pl.track
    }
    // Partie faite
    Rectangle {
        anchors.verticalCenter: parent.verticalCenter
        width: pl.done
        height: pl.thickness
        radius: height / 2
        color: pl.tint
        Behavior on width { NumberAnimation { duration: Motion.standard; easing.type: Easing.OutCubic } }
    }
}
