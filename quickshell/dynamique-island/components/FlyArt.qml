// Pochette qui glisse de la carte de survol à la carte média (même idée que l'heure qui glisse vers le centre de contrôle).
import QtQuick
import Quickshell.Widgets
import "../Singletons"

ClippingRectangle {
    id: fly

    property var host: null
    property string source: ""
    /** Vinyle : la pochette voyage en disque. */
    property bool disc: false
    property real t: 0
    readonly property real s: host.s
    readonly property var target: host.mediaSurfOpen ? host.surfaceItem("media") : null
    readonly property real shift: target ? target.centerShift : 0

    function go(src, asDisc) {
        if (Flags.reduceMotion || src === "") return;
        source = src;
        disc = asDisc;
        flight.restart();
    }
    function lerp(a, b) { return a + (b - a) * t; }

    z: 60
    x: lerp(20 * s, 16 * s + shift)
    y: lerp(14 * s, disc ? 17.5 * s : 12 * s)
    width: lerp(114 * s, disc ? 77 * s : 88 * s)
    height: width
    radius: disc ? width / 2 : lerp(18 * s, Ui.shape(18) * s)
    color: "transparent"
    opacity: 0
    visible: opacity > 0.01

    Image {
        anchors.fill: parent
        source: fly.source
        sourceSize: Qt.size(320, 320)
        fillMode: Image.PreserveAspectCrop
        asynchronous: true
    }

    SequentialAnimation {
        id: flight
        PropertyAction { target: fly; property: "t"; value: 0 }
        PropertyAction { target: fly; property: "opacity"; value: 1 }
        NumberAnimation { target: fly; property: "t"; to: 1; duration: Motion.morph; easing.type: Motion.easeMorph; easing.bezierCurve: Motion.morphCurve }
        NumberAnimation { target: fly; property: "opacity"; to: 0; duration: Motion.fast }
    }
}
