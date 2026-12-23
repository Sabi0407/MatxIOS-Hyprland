import QtQuick
import QtQuick.Shapes
import "../Singletons"

/**
 * Plante de révision dans l'île (StudyPlant) : pot en terre cuite et plante qui grandit par stade (graine, pousse, jeune plante,
 * plante, en fleur), qui se balance doucement ; fanée (tige penchée, feuilles brunes) après 3 jours sans mode cours.
 * Dessin dans une grille de 16 × 18 unités, agrandie par `s` ; petit rebond quand elle change de stade.
 */
Item {
    id: g

    property real s: 1
    readonly property int stage: StudyPlant.stage
    readonly property bool wilted: StudyPlant.wilted

    width: 16 * s
    height: 18 * s

    readonly property color leaf: wilted ? "#a58f55" : "#6cc47c"
    readonly property color stem: wilted ? "#8a7444" : "#4f9a5c"
    readonly property color petal: wilted ? "#b58c8c" : "#ff7fa6"

    property real sway: 0
    SequentialAnimation on sway {
        running: g.visible
        loops: Animation.Infinite
        NumberAnimation { from: -1; to: 1; duration: 2600; easing.type: Easing.InOutSine }
        NumberAnimation { from: 1; to: -1; duration: 2600; easing.type: Easing.InOutSine }
    }
    property real pop: 1
    onStageChanged: popAnim.restart()
    SequentialAnimation {
        id: popAnim
        NumberAnimation { target: g; property: "pop"; to: 1.3; duration: 160; easing.type: Easing.OutQuad }
        NumberAnimation { target: g; property: "pop"; to: 1; duration: 420; easing.type: Easing.OutBack }
    }

    Item {
        width: 16
        height: 18
        transform: Scale { xScale: g.s; yScale: g.s }

        // Plante : pivote au ras du pot (balancement, ou tige penchée si fanée)
        Item {
            x: 8
            y: 11.4
            rotation: g.wilted ? 26 + g.sway * 0.8 : g.sway * 2.5
            scale: g.pop
            transformOrigin: Item.TopLeft
            Shape {
                x: -8
                y: -11.4
                preferredRendererType: Shape.CurveRenderer
                // Tige
                ShapePath {
                    fillColor: "transparent"
                    strokeColor: g.stage === 0 ? "transparent" : g.stem
                    strokeWidth: 0.9
                    capStyle: ShapePath.RoundCap
                    PathSvg { path: ["M 8 11.4 L 8 11.4", "M 8 11.4 L 8 8.6", "M 8 11.4 Q 7.8 8.6 8 6.4", "M 8 11.4 Q 7.6 7.6 8 4.2", "M 8 11.4 Q 7.6 7.6 8 3.4"][g.stage] }
                }
                // Feuilles (et bourgeon au stade 2)
                ShapePath {
                    fillColor: g.stage === 0 ? "#7b5a3a" : g.leaf
                    strokeColor: "transparent"
                    strokeWidth: 0
                    PathSvg {
                        path: [
                            "M 6.8 11 Q 8 9.6 9.2 11 Q 8 11.8 6.8 11 Z",
                            "M 8 9.4 Q 5.6 8.8 5.2 7.2 Q 7.4 7.4 8 9.4 Z M 8 9 Q 10.4 8.4 10.8 6.8 Q 8.6 7 8 9 Z",
                            "M 8 9.6 Q 4.8 9.2 4.2 6.8 Q 7.2 7 8 9.6 Z M 8 8 Q 11.2 7.6 11.8 5.2 Q 8.8 5.4 8 8 Z M 8 6.6 Q 7 5.4 8 4.4 Q 9 5.4 8 6.6 Z",
                            "M 8 10 Q 4.6 9.8 3.8 7.4 Q 7 7.4 8 10 Z M 8 8.8 Q 11.4 8.6 12.2 6.2 Q 9 6.2 8 8.8 Z M 7.9 6.8 Q 5.2 6.4 4.8 4.4 Q 7.4 4.6 7.9 6.8 Z M 8 5.6 Q 10.6 5.2 11 3.2 Q 8.4 3.4 8 5.6 Z",
                            "M 8 10 Q 4.6 9.8 3.8 7.4 Q 7 7.4 8 10 Z M 8 8.8 Q 11.4 8.6 12.2 6.2 Q 9 6.2 8 8.8 Z M 7.9 6.8 Q 5.2 6.4 4.8 4.4 Q 7.4 4.6 7.9 6.8 Z M 8 5.6 Q 10.6 5.2 11 3.2 Q 8.4 3.4 8 5.6 Z"
                        ][g.stage]
                    }
                }
                // Fleur (stade 4) : cinq pétales et un cœur jaune
                ShapePath {
                    fillColor: g.stage === 4 ? g.petal : "transparent"
                    strokeColor: "transparent"
                    strokeWidth: 0
                    PathAngleArc { centerX: 8; centerY: 1.9; radiusX: 1.1; radiusY: 1.1; startAngle: 0; sweepAngle: 360 }
                    PathAngleArc { centerX: 9.25; centerY: 2.8; radiusX: 1.1; radiusY: 1.1; startAngle: 0; sweepAngle: 360 }
                    PathAngleArc { centerX: 8.8; centerY: 4.3; radiusX: 1.1; radiusY: 1.1; startAngle: 0; sweepAngle: 360 }
                    PathAngleArc { centerX: 7.2; centerY: 4.3; radiusX: 1.1; radiusY: 1.1; startAngle: 0; sweepAngle: 360 }
                    PathAngleArc { centerX: 6.75; centerY: 2.8; radiusX: 1.1; radiusY: 1.1; startAngle: 0; sweepAngle: 360 }
                }
                ShapePath {
                    fillColor: g.stage === 4 ? "#ffd45c" : "transparent"
                    strokeColor: "transparent"
                    strokeWidth: 0
                    PathAngleArc { centerX: 8; centerY: 3.2; radiusX: 0.8; radiusY: 0.8; startAngle: 0; sweepAngle: 360 }
                }
            }
        }

        // Pot en terre cuite, par-dessus le pied de la tige
        Shape {
            anchors.fill: parent
            preferredRendererType: Shape.CurveRenderer
            ShapePath {
                fillColor: "#c96a3f"
                strokeColor: "transparent"
                strokeWidth: 0
                PathSvg { path: "M 4.2 12.6 L 11.8 12.6 L 10.9 17.4 Q 8 18.1 5.1 17.4 Z" }
            }
            ShapePath {
                fillColor: "#e3804e"
                strokeColor: "transparent"
                strokeWidth: 0
                PathRectangle { x: 3.4; y: 11.2; width: 9.2; height: 1.9; radius: 0.8 }
            }
        }
    }
}
