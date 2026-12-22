pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Effects
import QtQuick.Shapes
import Quickshell
import Quickshell.Io
import Quickshell.Hyprland
import Quickshell.Services.Mpris
import "../Singletons"
import "."

/** Extrait de Pill.qml (carte de l'île) : reçoit la pilule dans `pill`. */
Item {
    id: quickChooser
    required property var pill
    anchors.fill: parent
    anchors.margins: 6 * pill.s
    enabled: pill.mode === "quickChoose"
    /** Même carte pour la capture (Mod+S) et l'enregistrement vidéo. */
    readonly property bool photo: ScreenRec.quickKind === "photo"
    opacity: pill.mode === "quickChoose" ? Math.pow(pill.morphCloseness, 1.3) : 0
    visible: opacity > 0.01
    Behavior on opacity {
        NumberAnimation { duration: Motion.ms(90) }
    }

    // En-tête : point rouge, titre, réglages en cours
    Item {
        id: quickHead
        anchors.top: parent.top
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.leftMargin: 6 * pill.s
        anchors.rightMargin: 6 * pill.s
        height: 30 * pill.s

        Row {
            anchors.verticalCenter: parent.verticalCenter
            spacing: 9 * pill.s
            // Pastille tonale avec le point d'enregistrement qui respire.
            Rectangle {
                anchors.verticalCenter: parent.verticalCenter
                width: 24 * pill.s
                height: width
                radius: width / 2
                color: Qt.alpha(quickChooser.photo ? Theme.vermLit : Theme.stateBad, 0.18)
                GlyphIcon {
                    visible: quickChooser.photo
                    anchors.centerIn: parent
                    width: 13 * pill.s
                    height: width
                    name: "camera"
                    color: Theme.vermLit
                    stroke: 1.9
                }
                Rectangle {
                    visible: !quickChooser.photo
                    anchors.centerIn: parent
                    width: 9 * pill.s
                    height: width
                    radius: width / 2
                    color: Theme.stateBad
                    SequentialAnimation on opacity {
                        running: quickChooser.visible && !quickChooser.photo
                        loops: Animation.Infinite
                        NumberAnimation { from: 1; to: 0.4; duration: Motion.ms(800); easing.type: Easing.InOutSine }
                        NumberAnimation { from: 0.4; to: 1; duration: Motion.ms(800); easing.type: Easing.InOutSine }
                    }
                }
            }
            Text {
                anchors.verticalCenter: parent.verticalCenter
                text: quickChooser.photo ? "Capture d'écran" : "Enregistrer l'écran"
                color: Theme.cream
                font.family: Theme.font
                font.pixelSize: 13.5 * pill.s
                font.weight: Font.Bold
            }
        }
    }

    // Sources : un écran par tuile (portable, puis externe), puis « Fenêtre ou zone » — un seul clic.
    Row {
        id: quickSources
        anchors.top: quickHead.bottom
        anchors.topMargin: 8 * pill.s
        anchors.left: parent.left
        anchors.right: parent.right
        height: 94 * pill.s
        spacing: 10 * pill.s

        readonly property var sources: ScreenRec.monitors.map(function (m) {
            return { kind: m.name, icon: m.icon, label: m.titre, sub: m.w + " × " + m.h };
        }).concat([quickChooser.photo ? { kind: "window", icon: "scaling", label: "Zone ou fenêtre", sub: "Mod + S à nouveau" }
            : { kind: "window", icon: "app-window", label: "Zone ou fenêtre", sub: "Clic ou glisser" }])
          // Cadre mémorisé du dernier enregistrement de zone : un clic le refait.
          .concat((!quickChooser.photo && ScreenRec.lastRegionLabel.length > 0)
            ? [{ kind: "last", icon: "undo", label: "Dernière zone", sub: ScreenRec.lastRegionLabel }] : [])

        Repeater {
            model: quickSources.sources
            SourceTile {
                required property var modelData
                width: (quickSources.width - quickSources.spacing * (quickSources.sources.length - 1)) / quickSources.sources.length
                height: quickSources.height
                s: pill.s
                vertical: true
                icon: modelData.icon
                label: modelData.label
                sub: modelData.sub
                onClicked: pill.quickChooseSource(modelData.kind)
            }
        }
    }

    /** Options mémorisées (Flags via ScreenRec), sur deux rangées : son du bureau, micro et compte à rebours (0 → 3 → 5 → 10 s) ;
     *  préréglage (Léger / Standard / Max), arrêt automatique et cadre rouge autour de la zone. */
    Column {
        id: quickOptions
        visible: !quickChooser.photo
        anchors.top: quickSources.bottom
        anchors.topMargin: 10 * pill.s
        anchors.horizontalCenter: parent.horizontalCenter
        spacing: 8 * pill.s

        Row {
            anchors.horizontalCenter: parent.horizontalCenter
            height: 32 * pill.s
            spacing: 8 * pill.s
            Repeater {
                model: [
                    { id: "desk", label: "Son", glyph: "speaker", glyphOff: "speaker-off" },
                    { id: "mic", label: "Micro", glyph: "mic", glyphOff: "mic-off" },
                    { id: "timer", label: "", glyph: "stopwatch", glyphOff: "stopwatch" }
                ]
                delegate: quickChip
            }
        }
    }

    Component {
        id: quickChip
        Rectangle {
            id: qOpt
            required property var modelData
            readonly property string cid: qOpt.modelData.id
            readonly property bool on: cid === "desk" ? ScreenRec.desktopOn
                : cid === "mic" ? ScreenRec.micOn
                : cid === "timer" ? Flags.recordCountdown > 0
                : cid === "preset" ? true
                : cid === "maxmin" ? Flags.recordMaxMin > 0
                : Flags.recordFrame
            readonly property string text: cid === "timer" ? (Flags.recordCountdown > 0 ? Flags.recordCountdown + " s" : "Direct")
                : cid === "preset" ? ScreenRec.presetLabel + " · " + ScreenRec.fps + " i/s"
                : cid === "maxmin" ? (Flags.recordMaxMin > 0 ? "Arrêt " + Flags.recordMaxMin + " min" : "Sans limite")
                : qOpt.modelData.label
            width: qOptRow.implicitWidth + 26 * pill.s
            height: parent.height
            radius: height / 2
            // Material : puce pleine (conteneur primaire) quand l'option est active, tonale sinon ; pas de contour.
            color: Ui.material ? (qOpt.on ? (qOptArea.containsMouse ? Ui.tileOnHover : Ui.tileOn) : (qOptArea.containsMouse ? Ui.tonalHover : Ui.tonal))
                : (qOpt.on ? Qt.alpha(Theme.vermLit, 0.16) : (qOptArea.containsMouse ? Theme.frameBg : "transparent"))
            border.width: Ui.material ? 0 : 1
            border.color: qOpt.on ? Qt.alpha(Theme.vermLit, 0.5) : Theme.frameBorder
            Behavior on color { ColorAnimation { duration: Motion.fast } }

            Row {
                id: qOptRow
                anchors.centerIn: parent
                spacing: 6 * pill.s
                GlyphIcon {
                    anchors.verticalCenter: parent.verticalCenter
                    width: 12 * pill.s
                    height: 12 * pill.s
                    name: qOpt.on ? qOpt.modelData.glyph : qOpt.modelData.glyphOff
                    color: qOpt.on ? (Ui.material ? Ui.tileOnText : Theme.vermLit) : Theme.iconDim
                    stroke: 1.8
                }
                Text {
                    anchors.verticalCenter: parent.verticalCenter
                    text: qOpt.text
                    color: qOpt.on ? (Ui.material ? Ui.tileOnText : Theme.cream) : Theme.subtle
                    font.family: Theme.font
                    font.pixelSize: 11 * pill.s
                    font.weight: Font.DemiBold
                }
            }

            MouseArea {
                id: qOptArea
                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: {
                    if (qOpt.cid === "desk") ScreenRec.desktopOn = !ScreenRec.desktopOn;
                    else if (qOpt.cid === "mic") ScreenRec.micOn = !ScreenRec.micOn;
                    else if (qOpt.cid === "preset") ScreenRec.cyclePreset();
                    else if (qOpt.cid === "maxmin") ScreenRec.cycleMaxMin();
                    else if (qOpt.cid === "frame") Flags.recordFrame = !Flags.recordFrame;
                    else {
                        var steps = [0, 3, 5, 10];
                        Flags.recordCountdown = steps[(steps.indexOf(Flags.recordCountdown) + 1) % steps.length];
                    }
                }
            }
        }
    }
}
