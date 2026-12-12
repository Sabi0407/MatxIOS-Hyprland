import QtQuick
import QtQuick.Shapes
import "../Singletons"

/**
 * Fine ligne de progression des transferts. Droite par défaut ; en Material avec « Progression ondulée » (`Ui.waveBar`) la partie
 * faite ondule, façon indicateur de progression Android, et avance doucement ; la partie restante reste une ligne droite
 * pâle. `frac` = 0..1 (une valeur négative masque la ligne).
 */
Item {
    id: pl

    property real s: 1
    property real frac: -1
    property bool wavy: Ui.waveBar
    property bool animated: true
    property color tint: Theme.vermLit
    property color track: Qt.alpha(Theme.cream, 0.16)
    property real thickness: 2 * s
    property real amp: 1.5 * s
    property real wavelength: 13 * s

    readonly property real done: Math.max(0, Math.min(1, frac)) * width
    implicitHeight: wavy ? 2 * amp + thickness : thickness
    height: implicitHeight
    visible: frac >= 0
    clip: false

    property real phase: 0
    NumberAnimation on phase {
        running: pl.wavy && pl.animated && pl.visible && !Flags.reduceMotion && pl.frac >= 0 && pl.frac < 1
        from: 0; to: 2 * Math.PI; duration: 1500; loops: Animation.Infinite
    }

    // Partie restante : ligne droite pâle
    Rectangle {
        anchors.verticalCenter: parent.verticalCenter
        x: pl.done
        width: Math.max(0, pl.width - pl.done)
        height: pl.thickness
        radius: height / 2
        color: pl.track
    }
    // Partie faite, droite
    Rectangle {
        visible: !pl.wavy
        anchors.verticalCenter: parent.verticalCenter
        width: pl.done
        height: pl.thickness
        radius: height / 2
        color: pl.tint
        Behavior on width { NumberAnimation { duration: Motion.standard; easing.type: Easing.OutCubic } }
    }
    // Partie faite, ondulée
    Shape {
        visible: pl.wavy && pl.done > pl.thickness
        anchors.fill: parent
        preferredRendererType: Shape.CurveRenderer
        ShapePath {
            strokeColor: pl.tint
            strokeWidth: pl.thickness
            fillColor: "transparent"
            capStyle: ShapePath.RoundCap
            joinStyle: ShapePath.RoundJoin
            PathPolyline {
                path: {
                    var pts = [], L = pl.done, step = Math.max(2, 2.5 * pl.s), cy = pl.height / 2;
                    // L'onde s'aplatit aux deux bouts : le trait commence et finit sur l'axe.
                    for (var x = 0; x <= L; x += step) {
                        var edge = Math.min(1, x / (6 * pl.s), (L - x) / (6 * pl.s));
                        pts.push(Qt.point(x, cy + pl.amp * Math.max(0, edge) * Math.sin(2 * Math.PI * x / pl.wavelength - pl.phase)));
                    }
                    pts.push(Qt.point(L, cy));
                    return pts;
                }
            }
        }
    }
}
