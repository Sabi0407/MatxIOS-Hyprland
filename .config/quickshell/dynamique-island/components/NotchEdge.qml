// Liseré d'alerte qui suit le contour de l'encoche (Barre) : batterie faible (rouge), VPN coupé (orange ou rouge), VPN connecté (éclat vert).
import QtQuick
import QtQuick.Shapes
import "../Singletons"

Item {
    id: edge

    property real s: 1
    /** Largeur du corps de l'encoche, sans les raccords. */
    property real bodyW: 0
    property real bodyH: 0

    readonly property real r: 11 * s
    readonly property real corner: Math.min(bodyH / 2, 19 * s)
    readonly property real low: bodyH - 0.8 * s

    property bool armed: false
    property bool flash: false
    readonly property bool vpnBad: armed && Flags.protonWanted && !Vpn.protonConnected && !Vpn.protonToggling
    readonly property bool battBad: Battery.present && Battery.low
    readonly property bool on: flash || battBad || vpnBad
    readonly property color tint: flash ? Theme.stateGood : battBad ? Theme.stateBad : Vpn.killSwitch ? Theme.stateBad : Theme.onGlow

    x: -r
    width: bodyW + 2 * r
    height: bodyH
    opacity: on ? 1 : 0
    visible: opacity > 0.01
    Behavior on opacity { NumberAnimation { duration: Motion.ms(420) } }

    // Pas d'alerte pendant les premières secondes : l'état du VPN n'est pas encore lu.
    Timer { interval: 8000; running: true; onTriggered: edge.armed = true }
    Timer { id: flashTimer; interval: 1600; onTriggered: edge.flash = false }
    Connections {
        target: Vpn
        function onProtonConnectedChanged() {
            if (edge.armed && Vpn.protonConnected) { edge.flash = true; flashTimer.restart(); }
        }
    }

    Shape {
        anchors.fill: parent
        preferredRendererType: Shape.CurveRenderer
        ShapePath {
            strokeWidth: 1.6 * edge.s
            strokeColor: edge.tint
            fillColor: "transparent"
            capStyle: ShapePath.RoundCap
            startX: 0
            startY: 0.8 * edge.s
            PathArc { x: edge.r; y: edge.r; radiusX: edge.r; radiusY: edge.r; direction: PathArc.Clockwise }
            PathLine { x: edge.r; y: edge.low - edge.corner }
            PathArc { x: edge.r + edge.corner; y: edge.low; radiusX: edge.corner; radiusY: edge.corner; direction: PathArc.Counterclockwise }
            PathLine { x: edge.r + edge.bodyW - edge.corner; y: edge.low }
            PathArc { x: edge.r + edge.bodyW; y: edge.low - edge.corner; radiusX: edge.corner; radiusY: edge.corner; direction: PathArc.Counterclockwise }
            PathLine { x: edge.r + edge.bodyW; y: edge.r }
            PathArc { x: edge.width; y: 0.8 * edge.s; radiusX: edge.r; radiusY: edge.r; direction: PathArc.Clockwise }
        }
    }
}
