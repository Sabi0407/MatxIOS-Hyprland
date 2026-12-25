pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Wayland
import "../Singletons"

/**
 * Cadre de l'enregistrement vidéo, une fenêtre par écran (calque au-dessus de tout, sans souris ni clavier).
 *  - Compte à rebours : le reste de l'écran s'assombrit autour de la zone choisie et un grand chiffre bat au centre de la zone
 *    (l'assombrissement disparaît avant le premier cliché : jamais dans la vidéo) ;
 *  - Enregistrement d'une zone : liseré rouge fin posé juste AUTOUR du cadre (jamais dedans : la vidéo est découpée à l'intérieur),
 *    qui respire, passe à l'ambre en pause, avec une pastille « REC 0:42 » hors de la zone quand il y a de la place ;
 *  - Écran entier : pas de cadre (rien ne tient hors de l'écran).
 * Réglage : Flags.recordFrame (Cadre, dans le choix d'enregistrement).
 */
PanelWindow {
    id: win

    required property var modelData
    screen: modelData

    readonly property var fr: ScreenRec.frameRect
    /** Zone en coordonnées de cet écran. */
    readonly property real rx: fr ? fr.x - modelData.x : 0
    readonly property real ry: fr ? fr.y - modelData.y : 0
    readonly property real rw: fr ? fr.w : 0
    readonly property real rh: fr ? fr.h : 0
    readonly property bool onThisScreen: fr !== null && rx < modelData.width && ry < modelData.height && rx + rw > 0 && ry + rh > 0
    readonly property bool counting: ScreenRec.counting
    readonly property bool wantCount: counting && onThisScreen
    readonly property bool wantFrame: ScreenRec.recording && Flags.recordFrame && onThisScreen && fr !== null && !fr.screen

    visible: wantCount || wantFrame
    color: "transparent"
    exclusionMode: ExclusionMode.Ignore
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.namespace: "dynamique-island-recframe"
    WlrLayershell.keyboardFocus: WlrKeyboardFocus.None
    anchors { top: true; left: true; right: true; bottom: true }
    mask: Region {}

    readonly property color recColor: ScreenRec.paused ? Theme.stateMid : Theme.stateBad

    // ── Compte à rebours : voile autour de la zone (si c'est une zone) + chiffre
    Item {
        anchors.fill: parent
        visible: win.wantCount
        readonly property bool zone: win.fr !== null && !win.fr.screen
        Rectangle { visible: parent.zone; color: Qt.rgba(0, 0, 0, 0.42); x: 0; y: 0; width: parent.width; height: Math.max(0, win.ry) }
        Rectangle { visible: parent.zone; color: Qt.rgba(0, 0, 0, 0.42); x: 0; y: win.ry + win.rh; width: parent.width; height: Math.max(0, parent.height - win.ry - win.rh) }
        Rectangle { visible: parent.zone; color: Qt.rgba(0, 0, 0, 0.42); x: 0; y: win.ry; width: Math.max(0, win.rx); height: win.rh }
        Rectangle { visible: parent.zone; color: Qt.rgba(0, 0, 0, 0.42); x: win.rx + win.rw; y: win.ry; width: Math.max(0, parent.width - win.rx - win.rw); height: win.rh }

        Item {
            id: numBox
            readonly property real side: Math.max(120, Math.min(win.rw, win.rh, 520) * 0.45)
            x: win.rx + win.rw / 2 - width / 2
            y: win.ry + win.rh / 2 - height / 2
            width: side
            height: side
            // Disque tonal + chiffre : le chiffre « bat » à chaque seconde.
            Rectangle {
                anchors.fill: parent
                radius: width / 2
                color: Qt.rgba(0, 0, 0, 0.5)
                border.width: 2
                border.color: Qt.alpha(Theme.stateBad, 0.9)
            }
            Text {
                id: numText
                anchors.centerIn: parent
                text: ScreenRec.countdown
                color: "white"
                font.family: Theme.font
                font.weight: Font.ExtraBold
                font.pixelSize: Math.round(numBox.side * 0.55)
                font.features: { "tnum": 1 }
                onTextChanged: pop.restart()
                SequentialAnimation {
                    id: pop
                    NumberAnimation { target: numText; property: "scale"; from: 1.35; to: 1; duration: Motion.ms(320); easing.type: Easing.OutBack }
                }
            }
        }
        Text {
            x: win.rx + win.rw / 2 - width / 2
            y: numBox.y + numBox.height + 14
            text: "Enregistrement dans " + ScreenRec.countdown + " s"
            color: Qt.rgba(1, 1, 1, 0.92)
            font.family: Theme.font
            font.pixelSize: 15
            font.weight: Font.DemiBold
        }
    }

    // ── Enregistrement : liseré posé autour de la zone
    Item {
        id: ring
        anchors.fill: parent
        visible: win.wantFrame
        opacity: 1
        SequentialAnimation on opacity {
            running: win.wantFrame && !ScreenRec.paused
            loops: Animation.Infinite
            NumberAnimation { from: 1; to: 0.45; duration: Motion.ms(900); easing.type: Easing.InOutSine }
            NumberAnimation { from: 0.45; to: 1; duration: Motion.ms(900); easing.type: Easing.InOutSine }
            onRunningChanged: if (!running) ring.opacity = 1
        }
        // Trait de 2 px, à 1 px de la zone : tout est à l'extérieur du cadre filmé.
        Rectangle {
            x: win.rx - 3
            y: win.ry - 3
            width: win.rw + 6
            height: win.rh + 6
            radius: 7
            color: "transparent"
            border.width: 2
            border.color: win.recColor
        }
        // Pastille REC : au-dessus du cadre, sinon en dessous ; rien si l'écran n'a pas la place.
        Rectangle {
            readonly property real h: 22
            readonly property bool above: win.ry - 3 - h - 6 >= 0
            readonly property bool below: win.ry + win.rh + 3 + 6 + h <= win.modelData.height
            visible: above || below
            x: Math.max(0, Math.min(win.modelData.width - width, win.rx - 3))
            y: above ? win.ry - 3 - h - 6 : win.ry + win.rh + 9
            height: h
            width: recLabel.implicitWidth + 22
            radius: h / 2
            color: Qt.alpha(win.recColor, 0.92)
            Row {
                anchors.centerIn: parent
                spacing: 6
                Rectangle { anchors.verticalCenter: parent.verticalCenter; width: 7; height: 7; radius: 4; color: "white"; opacity: ScreenRec.paused ? 0.6 : 1 }
                Text {
                    id: recLabel
                    anchors.verticalCenter: parent.verticalCenter
                    text: (ScreenRec.paused ? "PAUSE " : "REC ") + Math.floor(ScreenRec.elapsed / 60) + ":" + ("0" + (ScreenRec.elapsed % 60)).slice(-2)
                    color: "white"
                    font.family: Theme.font
                    font.pixelSize: 12
                    font.weight: Font.Bold
                    font.features: { "tnum": 1 }
                }
            }
        }
    }
}
