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
    id: dragOverView
    required property var pill
    anchors.fill: parent
    anchors.margins: 11 * pill.s
    enabled: pill.mode === "dragOver"
    opacity: pill.mode === "dragOver" ? Math.pow(pill.morphCloseness, 1.2) : 0
    visible: opacity > 0.01

    Behavior on opacity { NumberAnimation { duration: Motion.standard; easing.type: Motion.easeStandard } }

    readonly property color accent: (pill.dragStage === "bad" || pill.dragStage === "fail") ? "#e0533f"
        : (pill.dragStage === "jelly" || pill.dragStage === "tsconvert" ? Theme.onGlow : Theme.vermLit)
    readonly property real brLen: 15 * pill.s
    readonly property real brThick: 2 * pill.s

    // Zone de dépôt (Material et verre liquide, même forme) : surface arrondie, contour en pointillés qui avance,
    // légère respiration tant qu'on survole. Remplace les quatre coins de « viseur » du style classique à plat.
    readonly property bool modern: Ui.material || Ui.liquid
    Item {
        id: dropZone
        visible: dragOverView.modern
        anchors.fill: parent
        anchors.margins: -2 * pill.s
        readonly property bool waiting: pill.dragStage !== "installing" && pill.dragStage !== "done" && pill.dragStage !== "bad" && pill.dragStage !== "fail"
        Rectangle {
            id: dzFill
            anchors.fill: parent
            radius: Ui.shape(22) * pill.s
            // Material : teinte d'accent douce ; verre liquide : voile blanc translucide + lueur de bord.
            color: Ui.material ? Qt.alpha(dragOverView.accent, 0.10) : Qt.rgba(1, 1, 1, 0.07)
            border.width: Ui.liquid ? 1 : 0
            border.color: Qt.rgba(1, 1, 1, 0.28)
            SequentialAnimation on opacity {
                running: dropZone.waiting && dragOverView.visible
                loops: Animation.Infinite
                NumberAnimation { from: 1; to: 0.68; duration: Motion.ms(900); easing.type: Easing.InOutSine }
                NumberAnimation { from: 0.68; to: 1; duration: Motion.ms(900); easing.type: Easing.InOutSine }
            }
        }
        Shape {
            anchors.fill: parent
            antialiasing: true
            layer.enabled: true
            layer.samples: 4
            ShapePath {
                id: dzPath
                strokeColor: Qt.alpha(dragOverView.accent, Ui.liquid ? 0.85 : 0.7)
                strokeWidth: 1.6 * pill.s
                fillColor: "transparent"
                capStyle: ShapePath.RoundCap
                strokeStyle: ShapePath.DashLine
                dashPattern: [3, 4.5]
                // Les pointillés avancent doucement tant qu'on attend le dépôt.
                NumberAnimation on dashOffset { running: dropZone.waiting && dragOverView.visible; from: 0; to: 15; duration: 1400; loops: Animation.Infinite }
                readonly property real r: Ui.shape(22) * pill.s
                readonly property real w: dropZone.width - 2
                readonly property real h: dropZone.height - 2
                startX: 1 + dzPath.r; startY: 1
                PathLine { x: 1 + dzPath.w - dzPath.r; y: 1 }
                PathArc { x: 1 + dzPath.w; y: 1 + dzPath.r; radiusX: dzPath.r; radiusY: dzPath.r }
                PathLine { x: 1 + dzPath.w; y: 1 + dzPath.h - dzPath.r }
                PathArc { x: 1 + dzPath.w - dzPath.r; y: 1 + dzPath.h; radiusX: dzPath.r; radiusY: dzPath.r }
                PathLine { x: 1 + dzPath.r; y: 1 + dzPath.h }
                PathArc { x: 1; y: 1 + dzPath.h - dzPath.r; radiusX: dzPath.r; radiusY: dzPath.r }
                PathLine { x: 1; y: 1 + dzPath.r }
                PathArc { x: 1 + dzPath.r; y: 1; radiusX: dzPath.r; radiusY: dzPath.r }
            }
        }
    }

    Repeater {
        visible: !dragOverView.modern
        model: dragOverView.modern ? [] : [[0, 0], [1, 0], [0, 1], [1, 1]]
        delegate: Item {
            id: corner
            required property var modelData
            readonly property bool rightSide: modelData[0] === 1
            readonly property bool bottomSide: modelData[1] === 1
            x: rightSide ? dragOverView.width - dragOverView.brLen : 0
            y: bottomSide ? dragOverView.height - dragOverView.brLen : 0
            width: dragOverView.brLen
            height: dragOverView.brLen

            Rectangle {
                width: dragOverView.brLen
                height: dragOverView.brThick
                radius: dragOverView.brThick / 2
                color: dragOverView.accent
                anchors.top: corner.bottomSide ? undefined : parent.top
                anchors.bottom: corner.bottomSide ? parent.bottom : undefined
                anchors.left: corner.rightSide ? undefined : parent.left
                anchors.right: corner.rightSide ? parent.right : undefined
            }
            Rectangle {
                width: dragOverView.brThick
                height: dragOverView.brLen
                radius: dragOverView.brThick / 2
                color: dragOverView.accent
                anchors.top: corner.bottomSide ? undefined : parent.top
                anchors.bottom: corner.bottomSide ? parent.bottom : undefined
                anchors.left: corner.rightSide ? undefined : parent.left
                anchors.right: corner.rightSide ? parent.right : undefined
            }
        }
    }

    Column {
        anchors.centerIn: parent
        width: parent.width - 44 * pill.s
        spacing: 7 * pill.s

        Item {
            anchors.horizontalCenter: parent.horizontalCenter
            width: (dragOverView.modern ? 46 : 26) * pill.s
            height: width

            // Onde qui s'étend depuis le badge tant qu'on attend le dépôt (appel visuel : « lâche ici »).
            Rectangle {
                id: dzRing
                visible: dragOverView.modern && dropZone.waiting
                anchors.centerIn: parent
                width: parent.width
                height: width
                radius: width / 2
                color: "transparent"
                border.width: 1.6 * pill.s
                border.color: dragOverView.accent
                transformOrigin: Item.Center
                ParallelAnimation {
                    running: dzRing.visible && dragOverView.visible
                    loops: Animation.Infinite
                    NumberAnimation { target: dzRing; property: "scale"; from: 1; to: 1.9; duration: Motion.ms(1300); easing.type: Easing.OutCubic }
                    NumberAnimation { target: dzRing; property: "opacity"; from: 0.55; to: 0; duration: Motion.ms(1300); easing.type: Easing.OutCubic }
                }
            }

            // Badge rond (Material / verre liquide) : fond d'accent, léger rebond à l'arrivée.
            Rectangle {
                visible: dragOverView.modern
                anchors.fill: parent
                radius: width / 2
                color: Ui.material ? Qt.alpha(dragOverView.accent, 0.20) : Qt.rgba(1, 1, 1, 0.14)
                border.width: Ui.liquid ? 1 : 0
                border.color: Qt.rgba(1, 1, 1, 0.35)
                scale: dragOverView.visible ? 1 : 0.6
                Behavior on scale { NumberAnimation { duration: Motion.ms(380); easing.type: Easing.OutBack; easing.overshoot: 1.8 } }
            }

            GlyphIcon {
                id: dragGlyph
                anchors.centerIn: parent
                width: (dragOverView.modern ? 22 : 26) * pill.s
                height: width
                stroke: 2
                forceMaterial: pill.dragStage === "jelly"
                color: dragOverView.accent
                name: (pill.dragStage === "bad" || pill.dragStage === "fail") ? "close"
                    : (pill.dragStage === "installing" ? "reboot"
                    : (pill.dragStage === "done" ? "check"
                    : (pill.dragStage === "jelly" ? "jellyfin"
                    : (pill.dragStage === "tsconvert" ? "video" : "download"))))

                RotationAnimation on rotation {
                    running: pill.dragStage === "installing"
                    loops: Animation.Infinite
                    from: 0
                    to: 360
                    duration: Motion.ms(900)
                }
                onNameChanged: if (pill.dragStage !== "installing") rotation = 0
            }
        }

        Text {
            anchors.horizontalCenter: parent.horizontalCenter
            text: pill.dragStage === "bad" ? "Installation impossible"
                : (pill.dragStage === "fail" ? "Échec de l'installation"
                : (pill.dragStage === "installing" ? ("Installation"
                    + (pill.installPct.length > 0 ? " " + pill.installPct : "")
                    + (pill.installSeconds >= 3 ? "  " + Math.floor(pill.installSeconds / 60) + ":" + String(pill.installSeconds % 60).padStart(2, "0") : ""))
                : (pill.dragStage === "done" ? (pill.installFailed ? "Installe, echecs partiels"
                    : (!pill.installedApp && pill.installKind === "wallpaper" ? "Fond d'ecran defini"
                    : (!pill.installedApp && pill.installKind === "font" ? "Police installee"
                    : (pill.installAction === "updated" ? "Mis a jour"
                    : (pill.installAction === "reinstalled" ? "Reinstalle" : "Installe")))))
                : (pill.dragStage === "jelly" ? "Déposer pour envoyer à Jellyfin"
                : (pill.dragStage === "tsconvert" ? "Déposer pour convertir en MP4" : "Déposer pour installer")))))
            color: Theme.cream
            font.family: Theme.font
            font.pixelSize: 13 * pill.s
            font.weight: Font.Medium
        }

        Text {
            anchors.horizontalCenter: parent.horizontalCenter
            width: parent.width
            horizontalAlignment: Text.AlignHCenter
            text: pill.dragStage === "installing" && pill.installLine.length > 0 ? pill.installLine : pill.dragName
            color: Theme.subtle
            font.family: Theme.font
            font.pixelSize: 11 * pill.s
            elide: Text.ElideMiddle
            maximumLineCount: 1
        }
    }
}
