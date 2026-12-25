// Bulle micro / caméra (Bubble) : seulement quand une application les utilise (ambre si le micro est coupé).
import QtQuick
import "../Singletons"

Capsule {
    id: pb

    bigger: true
    waveAmp: 0
    width: baseH + (MicUse.active && Camera.inUse ? 20 * s : 0)

    Row {
        anchors.centerIn: parent
        spacing: 6 * pb.s
        GlyphIcon {
            visible: MicUse.active
            width: 14 * pb.s
            height: width
            forceMaterial: true
            name: MicUse.muted ? "mic-off" : "mic"
            color: MicUse.muted ? Theme.stateMid : Theme.stateGood
            stroke: 2.2
        }
        GlyphIcon {
            visible: Camera.inUse
            width: 14 * pb.s
            height: width
            forceMaterial: true
            name: "webcam"
            color: Theme.stateGood
            stroke: 2.2
        }
    }
}
