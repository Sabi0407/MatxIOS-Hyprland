import QtQuick
import "../Singletons"

/**
 * Voyants dans l'île (Dynamic V2), comme Samsung : micro et webcam en vert, seulement quand une application les utilise
 * (ambre si le micro est coupé). Le nom de l'application s'affiche dans la carte de survol (DynamicHover).
 */
Row {
    id: dots

    property real s: 1
    readonly property bool micOn: MicUse.active
    readonly property bool camOn: Camera.inUse
    readonly property bool any: micOn || camOn

    spacing: 5 * s

    GlyphIcon {
        visible: dots.micOn
        width: 12 * dots.s
        height: 12 * dots.s
        name: MicUse.muted ? "mic-off" : "mic"
        color: MicUse.muted ? Theme.stateMid : Theme.stateGood
        stroke: 2.2
    }
    GlyphIcon {
        visible: dots.camOn
        width: 12 * dots.s
        height: 12 * dots.s
        name: "webcam"
        color: Theme.stateGood
        stroke: 2.2
    }
}
