// Raccord évasé de l'encoche (Barre) : le petit arrondi concave entre le bord de l'écran et le côté de la pilule.
import QtQuick
import QtQuick.Shapes
import "../Singletons"

Shape {
    id: ear

    property bool rightSide: false
    property real r: 11
    property color fill: Theme.cardTop

    width: r
    height: r
    preferredRendererType: Shape.CurveRenderer

    ShapePath {
        strokeWidth: -1
        fillColor: ear.fill
        startX: ear.rightSide ? ear.r : 0
        startY: 0
        PathLine { x: ear.rightSide ? 0 : ear.r; y: 0 }
        PathLine { x: ear.rightSide ? 0 : ear.r; y: ear.r }
        PathArc {
            x: ear.rightSide ? ear.r : 0
            y: 0
            radiusX: ear.r
            radiusY: ear.r
            direction: ear.rightSide ? PathArc.Clockwise : PathArc.Counterclockwise
        }
    }
}
