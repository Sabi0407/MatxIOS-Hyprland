pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Shapes
import Quickshell
import Quickshell.Wayland
import "../Singletons"

/** Coins d'écran arrondis : quatre petits calques noirs qui laissent passer les clics. Couche « Top » : une fenêtre en plein
 *  écran les recouvre. Réglages › Fond d'écran › Effets du bureau. */
Variants {
    id: root

    readonly property int radius: 16      // même arrondi que les fenêtres (decoration.rounding)

    model: {
        if (!Flags.screenCorners)
            return [];
        var out = [];
        for (var i = 0; i < Quickshell.screens.length; i++)
            for (var c = 0; c < 4; c++)
                out.push({ scr: Quickshell.screens[i], corner: c });
        return out;
    }

    PanelWindow {
        id: win
        required property var modelData
        readonly property int corner: modelData.corner      // 0 haut gauche, 1 haut droit, 2 bas gauche, 3 bas droit
        screen: modelData.scr
        anchors { top: win.corner < 2; bottom: win.corner >= 2; left: win.corner % 2 === 0; right: win.corner % 2 === 1 }
        implicitWidth: root.radius
        implicitHeight: root.radius
        exclusionMode: ExclusionMode.Ignore
        WlrLayershell.layer: WlrLayer.Top
        WlrLayershell.namespace: "dynamique-island-screencorners"
        color: "transparent"
        mask: Region { }

        Shape {
            anchors.fill: parent
            preferredRendererType: Shape.CurveRenderer
            rotation: [0, 90, 270, 180][win.corner]
            ShapePath {
                fillColor: "black"
                strokeWidth: -1
                startX: 0; startY: 0
                PathLine { x: root.radius; y: 0 }
                PathArc { x: 0; y: root.radius; radiusX: root.radius; radiusY: root.radius; direction: PathArc.Counterclockwise }
                PathLine { x: 0; y: 0 }
            }
        }
    }
}
