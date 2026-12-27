import QtQuick
import "../Singletons"

/** Petit point qui bat : une action est en cours (connexion, jumelage…). */
Rectangle {
    id: pulse

    property real s: 1
    property bool running: false

    visible: running
    width: 5 * s
    height: width
    radius: width / 2
    color: Theme.cream

    SequentialAnimation on opacity {
        running: pulse.running
        loops: Animation.Infinite
        NumberAnimation { from: 0.3; to: 1; duration: Motion.pulse; easing.type: Easing.InOutSine }
        NumberAnimation { from: 1; to: 0.3; duration: Motion.pulse; easing.type: Easing.InOutSine }
    }
}
