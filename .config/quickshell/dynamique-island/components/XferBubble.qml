// Petite bulle ronde des transferts, détachée de l'île (Complet) : anneau d'avancement, détail au survol.
import QtQuick
import QtQuick.Shapes
import "../Singletons"

Capsule {
    id: xb

    readonly property real frac: Activity.allProgress
    readonly property bool expanded: capHovered && Activity.count > 0
    waveAmp: 0
    width: expanded ? baseH + label.width + 12 * s : baseH
    Behavior on width { NumberAnimation { duration: Motion.fast; easing.type: Motion.easeStandard } }

    Item {
        width: xb.baseH
        height: xb.baseH
        Shape {
            anchors.centerIn: parent
            width: xb.baseH - 8 * xb.s
            height: width
            preferredRendererType: Shape.CurveRenderer
            ShapePath {
                strokeColor: Qt.alpha(Theme.cream, 0.18)
                strokeWidth: 2 * xb.s
                fillColor: "transparent"
                PathAngleArc { centerX: (xb.baseH - 8 * xb.s) / 2; centerY: centerX; radiusX: centerX - xb.s; radiusY: radiusX; startAngle: 0; sweepAngle: 360 }
            }
            ShapePath {
                strokeColor: xb.frac >= 0 ? Theme.vermLit : "transparent"
                strokeWidth: 2 * xb.s
                fillColor: "transparent"
                capStyle: ShapePath.RoundCap
                PathAngleArc { centerX: (xb.baseH - 8 * xb.s) / 2; centerY: centerX; radiusX: centerX - xb.s; radiusY: radiusX; startAngle: -90; sweepAngle: 360 * Math.max(0, xb.frac) }
            }
        }
        GlyphIcon {
            anchors.centerIn: parent
            width: 10 * xb.s
            height: 10 * xb.s
            name: "arrow-down"
            color: Theme.cream
            stroke: 2.2
            forceMaterial: true
        }
    }
    Text {
        id: label
        x: xb.baseH
        anchors.verticalCenter: parent.verticalCenter
        width: Math.min(implicitWidth, 260 * xb.s)
        elide: Text.ElideRight
        text: Activity.line
        color: Theme.cream
        font.family: Theme.font
        font.pixelSize: 10.5 * xb.s
        font.weight: Font.Medium
        font.features: { "tnum": 1 }
        opacity: xb.expanded ? 1 : 0
        visible: opacity > 0.01
        Behavior on opacity { NumberAnimation { duration: Motion.fast } }
    }
}
