// Barre : à la fermeture de l'aperçu d'une capture, sa miniature rentre dans l'encoche. Sa taille suit la boîte qui
// rétrécit : elle reste toujours dedans.
import QtQuick
import Quickshell.Widgets
import "../Singletons"

ClippingRectangle {
    id: fly

    property var host: null
    readonly property real s: host.s
    property real fromW: 0
    property bool on: false

    z: 60
    width: Math.max(16 * s, Math.min(fromW, host.width - 24 * s, (host.height - 10 * s) / 0.52))
    height: width * 0.52
    x: (host.width - width) / 2
    y: Math.max(0, (host.height - height) / 2)
    radius: Math.min(20 * s, height / 4)
    color: "transparent"
    opacity: 0
    visible: opacity > 0.01

    Image {
        id: img
        anchors.fill: parent
        cache: false
        sourceSize: Qt.size(480, 250)
        fillMode: Image.PreserveAspectCrop
    }

    Connections {
        target: Shot
        function onSwallowed() {
            if (!fly.host.stripBar || !fly.host.shotInIsland || Flags.reduceMotion) return;
            fly.fromW = fly.host.width - 36 * fly.s;
            img.source = "";
            img.source = "file://" + Shot.path;
            fly.host.swallowing = true;
            flight.restart();
        }
    }

    SequentialAnimation {
        id: flight
        PropertyAction { target: fly; property: "opacity"; value: 1 }
        PauseAnimation { duration: Motion.morph * 0.6 }
        PropertyAction { target: fly.host; property: "swallowing"; value: false }
        NumberAnimation { target: fly; property: "opacity"; to: 0; duration: Motion.ms(160) }
    }
}
