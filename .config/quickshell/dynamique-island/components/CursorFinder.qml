pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import "../Singletons"

/**
 * « Où est mon curseur ? » : trois anneaux se resserrent en 0,9 s autour du curseur, sur l'écran où il se trouve. Déclenché quand on secoue la souris
 * (hypr/configs/secousse-curseur.lua) ou par `qs ipc call dynamique-island findCursor`. Ne capte aucun clic ni aucune touche.
 */
Scope {
    id: root

    property string target: ""
    property real cx: 0
    property real cy: 0
    /** Incrémenté quand la position est connue : lance l'animation sur l'écran visé. */
    property int shot: 0

    function show() { probe.running = true; }

    Process {
        id: probe
        command: ["hyprctl", "cursorpos"]
        stdout: StdioCollector {
            onStreamFinished: {
                var m = this.text.trim().match(/(-?\d+)\D+(-?\d+)/);
                if (!m) return;
                var x = parseInt(m[1]), y = parseInt(m[2]);
                var sc = Quickshell.screens.find(function (s) { return x >= s.x && x < s.x + s.width && y >= s.y && y < s.y + s.height; });
                if (!sc) return;
                root.cx = x - sc.x;
                root.cy = y - sc.y;
                root.target = sc.name;
                root.shot++;
            }
        }
    }

    Variants {
        model: Quickshell.screens

        delegate: PanelWindow {
            id: win
            required property var modelData
            screen: modelData
            readonly property bool mine: root.target === modelData.name
            property bool active: false
            property real t: 0
            visible: active
            color: "transparent"
            exclusionMode: ExclusionMode.Ignore
            WlrLayershell.layer: WlrLayer.Overlay
            WlrLayershell.namespace: "dynamique-island-cursorfinder"
            WlrLayershell.keyboardFocus: WlrKeyboardFocus.None
            anchors { top: true; bottom: true; left: true; right: true }
            mask: Region { }

            Connections {
                target: root
                function onShotChanged() {
                    if (!win.mine) { win.active = false; return; }
                    win.t = 0;
                    win.active = true;
                    anim.restart();
                }
            }
            // Mouvement naturel : les anneaux se resserrent avec une décélération douce (OutQuart, comme une onde qui se retire), puis un point
            // « respire » au centre avec un léger dépassement (OutBack) avant de s'effacer.
            property real u: 0
            NumberAnimation { id: anim; target: win; property: "t"; from: 0; to: 1; duration: 1100; easing.type: Easing.OutQuart; onFinished: win.active = false }
            SequentialAnimation {
                id: pulse
                PauseAnimation { duration: 260 }
                NumberAnimation { target: win; property: "u"; from: 0; to: 1; duration: 520; easing.type: Easing.OutBack; easing.overshoot: 2.2 }
            }
            onActiveChanged: if (active) { u = 0; pulse.restart(); }

            // Lueur douce sous le curseur : trois disques empilés qui s'estompent sans bord dur.
            Repeater {
                model: [120, 84, 52]
                delegate: Rectangle {
                    required property int modelData
                    required property int index
                    width: modelData * (0.7 + 0.3 * win.u); height: width; radius: width / 2
                    x: root.cx - width / 2; y: root.cy - height / 2
                    color: Qt.rgba(1, 1, 1, (0.05 + index * 0.03) * Math.min(1, win.u * 1.4) * (1 - 0.6 * win.t))
                }
            }
            Repeater {
                model: [0, 0.14, 0.28]
                delegate: Item {
                    id: ring
                    required property real modelData
                    readonly property real p: Math.max(0, Math.min(1, (win.t - modelData) / 0.72))
                    readonly property real d: 540 - 460 * p
                    // Fondu d'entrée rapide puis sortie lente : l'anneau n'apparaît pas d'un coup.
                    opacity: p > 0 ? Math.min(1, p * 8) * Math.pow(1 - p, 0.8) : 0
                    Rectangle {
                        width: ring.d + 10; height: width; radius: width / 2
                        x: root.cx - width / 2; y: root.cy - height / 2
                        color: "transparent"; border.width: 2.5; border.color: Qt.rgba(0, 0, 0, 0.32)
                    }
                    Rectangle {
                        width: ring.d; height: width; radius: width / 2
                        x: root.cx - width / 2; y: root.cy - height / 2
                        color: "transparent"; border.width: 1.5 + 4.5 * (1 - ring.p); border.color: Theme.bright
                    }
                }
            }
        }
    }
}
