// Onde au clic d'une bulle : un disque clair qui part du point cliqué.
import QtQuick
import Quickshell.Widgets
import "../Singletons"

ClippingRectangle {
    id: root

    color: "transparent"

    function play(px, py) {
        if (Flags.reduceMotion) return;
        dot.cx = px;
        dot.cy = py;
        wave.restart();
    }

    Rectangle {
        id: dot
        property real cx: 0
        property real cy: 0
        property real d: 0
        x: cx - d / 2
        y: cy - d / 2
        width: d
        height: d
        radius: d / 2
        color: Theme.cream
        opacity: 0
    }
    ParallelAnimation {
        id: wave
        NumberAnimation { target: dot; property: "d"; from: 0; to: Math.max(root.width, root.height) * 2.4; duration: Motion.ms(420); easing.type: Easing.OutCubic }
        NumberAnimation { target: dot; property: "opacity"; from: 0.4; to: 0; duration: Motion.ms(420) }
    }
}
