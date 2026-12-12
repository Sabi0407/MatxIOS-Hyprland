pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import "../Singletons"

/**
 * Animation des écrans (Flags.displayZoomStyle : zoom et dézoom façon Windows, apparition, fondu, glissement, allumage) quand la disposition change (mode Étendu, Miroir, Externe seul, Portable seul) ou
 * quand le HDMI est branché : un instantané de l'écran (grim) recouvre l'écran, rétrécit un instant sur un fond noir (zoom arrière),
 * puis revient plein cadre avec un léger ressort (zoom avant) en révélant l'écran réel, dont l'effet de transition (DisplayFx) continue.
 * Déclenché par le même signal que DisplayFx (Displays.fx, 0,8 s après le dernier changement). Ne capte aucun clic.
 * Réglages : Flags.displayZoom et displayZoomStyle (Réglages › Écrans) ; rien si « animations réduites » est actif. Test : `ipc call dynamique-island screenZoom`.
 */
Scope {
    id: root

    property bool busy: false
    property var targets: []
    /** Incrémenté quand l'instantané est prêt (déclenche l'animation sur l'écran visé). */
    property int ready: 0
    readonly property string dir: Quickshell.env("XDG_RUNTIME_DIR") || "/tmp"

    /** Tous les écrans allumés (portable et externe) : une capture de chacun, puis l'animation sur chacun. */
    function play() {
        if (root.busy || !Flags.displayZoom || Flags.reduceMotion) return;
        var names = Quickshell.screens.map(function (s) { return s.name; });
        if (names.length === 0) return;
        root.busy = true;
        root.targets = names;
        grab.command = ["sh", "-c", "d=\"$1\"; shift; for o in \"$@\"; do grim -o \"$o\" \"$d/dynamique-island-screenzoom-$o.png\" || exit 1; done",
            "sh", root.dir].concat(names);
        grab.running = true;
    }
    Process {
        id: grab
        onExited: (code) => { if (code === 0) root.ready++; else root.busy = false; }
    }
    // Garde-fou : si l'animation ne démarre pas (capture lente), on libère au bout de 4 s.
    Timer { interval: 4000; running: root.busy; onTriggered: root.busy = false }

    Connections {
        target: Displays
        function onFx(kind, detail) { root.play(); }
    }

    Variants {
        model: Quickshell.screens

        delegate: PanelWindow {
            id: win
            required property var modelData
            screen: modelData
            readonly property bool mine: root.targets.indexOf(modelData.name) >= 0
            property bool active: false
            visible: active
            color: "transparent"
            exclusionMode: ExclusionMode.Ignore
            WlrLayershell.layer: WlrLayer.Overlay
            WlrLayershell.namespace: "dynamique-island-screenzoom"
            WlrLayershell.keyboardFocus: WlrKeyboardFocus.None
            anchors { top: true; bottom: true; left: true; right: true }
            mask: Region { }

            Connections {
                target: root
                function onReadyChanged() {
                    if (!win.mine) return;
                    snap.source = "";
                    snap.source = "file://" + root.dir + "/dynamique-island-screenzoom-" + win.modelData.name + ".png";
                }
            }

            Rectangle { id: backdrop; anchors.fill: parent; color: "black"; opacity: 0 }
            Item {
                id: stage
                width: parent.width
                height: parent.height
                transformOrigin: Item.Center
                transform: Scale { id: sq; origin.x: stage.width / 2; origin.y: stage.height / 2; xScale: 1; yScale: 1 }
                Image {
                    id: snap
                    anchors.fill: parent
                    cache: false
                    fillMode: Image.Stretch
                    smooth: true
                    onStatusChanged: {
                        if (status === Image.Ready && win.mine && !win.playing) win.begin();
                        else if (status === Image.Error && win.mine) root.busy = false;
                    }
                }
            }

            property bool playing: false
            /** Remet la scène à l'état de repos (image à l'échelle 1, centrée, opaque, sans fond noir). */
            function reset() {
                stage.x = 0; stage.y = 0; stage.scale = 1; stage.opacity = 1;
                sq.xScale = 1; sq.yScale = 1; backdrop.opacity = 0;
            }
            function finish() {
                win.reset();
                win.active = false;
                win.playing = false;
                snap.source = "";
                root.busy = false;
            }
            /** Style choisi (Flags.displayZoomStyle) : l'état de départ est posé AVANT d'afficher la fenêtre, pour éviter un éclair plein cadre. */
            function begin() {
                var st = Flags.displayZoomStyle;
                win.playing = true;
                win.reset();
                if (st === "apparition") { backdrop.opacity = 1; stage.scale = 1.18; stage.opacity = 0; }
                else if (st === "glisse") { backdrop.opacity = 1; stage.x = win.width; }
                else if (st === "allumage") { backdrop.opacity = 1; sq.xScale = 0.25; sq.yScale = 0.004; }
                win.active = true;
                if (st === "apparition") animApparition.start();
                else if (st === "fondu") animFondu.start();
                else if (st === "glisse") animGlisse.start();
                else if (st === "allumage") animAllumage.start();
                else animZoom.start();
            }

            // Zoom arrière : l'écran rétrécit et s'assombrit, puis revient plein cadre avec un léger ressort.
            SequentialAnimation {
                id: animZoom
                ParallelAnimation {
                    NumberAnimation { target: stage; property: "scale"; from: 1; to: 0.88; duration: Motion.fx(240); easing.type: Easing.OutCubic }
                    NumberAnimation { target: stage; property: "opacity"; from: 1; to: 0.8; duration: Motion.fx(240) }
                    NumberAnimation { target: backdrop; property: "opacity"; from: 0; to: 1; duration: Motion.fx(240) }
                }
                PauseAnimation { duration: Motion.fx(80) }
                ParallelAnimation {
                    NumberAnimation { target: stage; property: "scale"; to: 1; duration: Motion.fx(420); easing.type: Easing.OutBack; easing.overshoot: 1.4 }
                    NumberAnimation { target: stage; property: "opacity"; to: 1; duration: Motion.fx(300) }
                    NumberAnimation { target: backdrop; property: "opacity"; to: 0; duration: Motion.fx(420) }
                }
                ScriptAction { script: win.finish() }
            }
            // Apparition : l'écran sort du noir en zoomant depuis un peu plus grand (arrivée du bureau).
            SequentialAnimation {
                id: animApparition
                ParallelAnimation {
                    NumberAnimation { target: stage; property: "scale"; to: 1; duration: Motion.fx(560); easing.type: Easing.OutCubic }
                    NumberAnimation { target: stage; property: "opacity"; to: 1; duration: Motion.fx(380); easing.type: Easing.OutCubic }
                    NumberAnimation { target: backdrop; property: "opacity"; to: 0; duration: Motion.fx(560) }
                }
                ScriptAction { script: win.finish() }
            }
            // Fondu : l'écran passe par le noir et revient.
            SequentialAnimation {
                id: animFondu
                NumberAnimation { target: backdrop; property: "opacity"; from: 0; to: 1; duration: Motion.fx(220); easing.type: Easing.InOutSine }
                PauseAnimation { duration: Motion.fx(90) }
                NumberAnimation { target: backdrop; property: "opacity"; to: 0; duration: Motion.fx(360); easing.type: Easing.InOutSine }
                ScriptAction { script: win.finish() }
            }
            // Glissement : l'écran arrive de la droite.
            SequentialAnimation {
                id: animGlisse
                NumberAnimation { target: stage; property: "x"; to: 0; duration: Motion.fx(520); easing.type: Easing.OutCubic }
                ScriptAction { script: win.finish() }
            }
            // Allumage : une ligne lumineuse s'élargit puis s'ouvre en plein écran (écran qui s'allume).
            SequentialAnimation {
                id: animAllumage
                NumberAnimation { target: sq; property: "xScale"; to: 1; duration: Motion.fx(170); easing.type: Easing.OutQuad }
                NumberAnimation { target: sq; property: "yScale"; to: 1; duration: Motion.fx(360); easing.type: Easing.OutCubic }
                ScriptAction { script: win.finish() }
            }
        }
    }
}
