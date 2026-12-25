pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Wayland
import "../Singletons"

/**
 * Effet de transition quand la disposition des écrans change (Displays.fx) : mode Étendu, Miroir, Externe seul, Portable seul,
 * écran externe branché / débranché. Sur CHAQUE écran, pendant ~2,5 s : onde d'accent qui part du centre, lueur et balayage au bord
 * bas, et une carte de verre au centre avec un petit schéma animé des deux écrans (ils s'écartent, se superposent, s'éteignent,
 * arrivent ou partent). Ne capte aucun clic. Réglage : Flags.displayFx (Réglages › Écrans).
 */
Scope {
    id: root

    property string kind: ""
    property string detail: ""
    property int seq: 0

    readonly property var titles: ({
        "etendu": "Mode étendu", "externe-seul": "Écran externe seul", "interne-seul": "Portable seul",
        "plug": "Écran externe branché", "unplug": "Écran externe débranché"
    })
    readonly property var subs: ({
        "etendu": "Le bureau s'étend sur les deux écrans",
        "externe-seul": "Le portable est éteint", "interne-seul": "L'écran externe est désactivé",
        "plug": "", "unplug": "Retour sur le portable"
    })

    Connections {
        target: Displays
        function onFx(kind, detail) {
            if (!Flags.displayFx) return;
            root.kind = kind; root.detail = detail || ""; root.seq++;
        }
    }

    Variants {
        model: Quickshell.screens

        delegate: PanelWindow {
            id: win
            required property var modelData
            screen: modelData
            color: "transparent"
            visible: win.active
            exclusionMode: ExclusionMode.Ignore
            WlrLayershell.layer: WlrLayer.Overlay
            WlrLayershell.namespace: "dynamique-island-displayfx"
            WlrLayershell.keyboardFocus: WlrKeyboardFocus.None
            anchors { top: true; bottom: true; left: true; right: true }
            mask: Region { }

            property bool active: false
            // état animé du schéma (positions en pixels depuis le centre)
            property real intX: -62
            property real extX: 62
            property real intO: 1
            property real extO: 1
            property real intS: 1
            property real extS: 1
            property real intFill: 0
            property real extFill: 0
            property real cable: 0
            property real winT: -1        // fenêtre qui traverse d'un écran à l'autre (-1 = cachée, 0..1 = position)
            property real cardIn: 0       // 0..1 apparition de la carte
            property real glow: 0         // lueur du bas
            property real sweepT: 0       // balayage 0..1
            property int sweepDir: 1
            property real ringA: 0        // anneaux 0..1
            property real ringB: 0
            property string shownKind: ""

            Connections { target: root; function onSeqChanged() { win.play(); } }

            function prepare(k) {
                intO = 1; extO = 1; intS = 1; extS = 1; intFill = 0; extFill = 0; cable = 0; winT = -1;
                intX = -62; extX = 62; sweepDir = 1;
                if (k === "etendu") { intX = -14; extX = 14; extS = 0.9; sweepDir = 1; }
                else if (k === "externe-seul") { intFill = 0; sweepDir = 1; }
                else if (k === "interne-seul") { sweepDir = -1; }
                else if (k === "plug") { extO = 0; extX = 150; extS = 0.8; intX = -62; sweepDir = -1; }
                else if (k === "unplug") { sweepDir = 1; cable = 1; }
            }

            function play() {
                master.stop(); exitAnim.stop(); hold.stop();
                animEtendu.stop(); animExterne.stop(); animInterne.stop(); animPlug.stop(); animUnplug.stop();
                shownKind = root.kind;
                prepare(shownKind);
                cardIn = 0; glow = 0; sweepT = 0; ringA = 0; ringB = 0;
                active = true;
                master.start();
                var a = ({ "etendu": animEtendu, "externe-seul": animExterne, "interne-seul": animInterne, "plug": animPlug, "unplug": animUnplug })[shownKind];
                if (a) a.start();
                hold.restart();
            }

            Timer { id: hold; interval: Motion.fx(2300); onTriggered: exitAnim.start() }

            // ── Entrée commune : carte, lueur, onde, balayage
            ParallelAnimation {
                id: master
                NumberAnimation { target: win; property: "cardIn"; from: 0; to: 1; duration: Motion.fx(520); easing.type: Easing.OutBack; easing.overshoot: 1.25 }
                SequentialAnimation {
                    NumberAnimation { target: win; property: "glow"; to: 1; duration: Motion.fx(420); easing.type: Easing.OutCubic }
                    PauseAnimation { duration: Motion.fx(900) }
                    NumberAnimation { target: win; property: "glow"; to: 0.35; duration: Motion.fx(900); easing.type: Easing.InOutSine }
                }
                NumberAnimation { target: win; property: "sweepT"; from: 0; to: 1; duration: Motion.fx(900); easing.type: Easing.OutCubic }
                NumberAnimation { target: win; property: "ringA"; from: 0; to: 1; duration: Motion.fx(1100); easing.type: Easing.OutCubic }
                SequentialAnimation {
                    PauseAnimation { duration: Motion.fx(180) }
                    NumberAnimation { target: win; property: "ringB"; from: 0; to: 1; duration: Motion.fx(1100); easing.type: Easing.OutCubic }
                }
            }

            // ── Sortie
            SequentialAnimation {
                id: exitAnim
                ParallelAnimation {
                    NumberAnimation { target: win; property: "cardIn"; to: 0; duration: Motion.fx(360); easing.type: Easing.InCubic }
                    NumberAnimation { target: win; property: "glow"; to: 0; duration: Motion.fx(420); easing.type: Easing.InOutSine }
                }
                ScriptAction { script: win.active = false }
            }

            // ── Le schéma, une animation par type d'événement (démarrée par play())
            // Étendu : les deux écrans s'écartent, puis une fenêtre passe de l'un à l'autre
            SequentialAnimation {
                id: animEtendu
                PauseAnimation { duration: Motion.fx(200) }
                ParallelAnimation {
                    NumberAnimation { target: win; property: "intX"; to: -62; duration: Motion.fx(650); easing.type: Easing.OutBack; easing.overshoot: 1.3 }
                    NumberAnimation { target: win; property: "extX"; to: 62; duration: Motion.fx(650); easing.type: Easing.OutBack; easing.overshoot: 1.3 }
                    NumberAnimation { target: win; property: "extS"; to: 1; duration: Motion.fx(650); easing.type: Easing.OutCubic }
                }
                NumberAnimation { target: win; property: "winT"; from: 0; to: 1; duration: Motion.fx(800); easing.type: Easing.InOutCubic }
            }
            // Externe seul : le portable s'éteint, l'externe s'allume
            SequentialAnimation {
                id: animExterne
                PauseAnimation { duration: Motion.fx(200) }
                ParallelAnimation {
                    NumberAnimation { target: win; property: "intO"; to: 0.2; duration: Motion.fx(600); easing.type: Easing.InOutQuad }
                    NumberAnimation { target: win; property: "intS"; to: 0.88; duration: Motion.fx(600); easing.type: Easing.OutCubic }
                    NumberAnimation { target: win; property: "extFill"; to: 1; duration: Motion.fx(550); easing.type: Easing.OutCubic }
                    NumberAnimation { target: win; property: "extS"; to: 1.12; duration: Motion.fx(650); easing.type: Easing.OutBack; easing.overshoot: 1.6 }
                    NumberAnimation { target: win; property: "intX"; to: -78; duration: Motion.fx(600); easing.type: Easing.OutCubic }
                    NumberAnimation { target: win; property: "extX"; to: 36; duration: Motion.fx(600); easing.type: Easing.OutCubic }
                }
            }
            // Portable seul : l'externe s'éteint et s'éloigne, le portable passe au centre
            SequentialAnimation {
                id: animInterne
                PauseAnimation { duration: Motion.fx(150) }
                ParallelAnimation {
                    NumberAnimation { target: win; property: "extO"; to: 0; duration: Motion.fx(550); easing.type: Easing.InQuad }
                    NumberAnimation { target: win; property: "extS"; to: 0.7; duration: Motion.fx(550); easing.type: Easing.InCubic }
                    NumberAnimation { target: win; property: "extX"; to: 120; duration: Motion.fx(600); easing.type: Easing.InCubic }
                    NumberAnimation { target: win; property: "intX"; to: 0; duration: Motion.fx(700); easing.type: Easing.OutBack; easing.overshoot: 1.2 }
                    NumberAnimation { target: win; property: "intFill"; to: 1; duration: Motion.fx(600); easing.type: Easing.OutCubic }
                }
            }
            // Branchement : l'écran externe arrive en rebondissant, le câble se tend, l'écran s'allume
            SequentialAnimation {
                id: animPlug
                PauseAnimation { duration: Motion.fx(120) }
                ParallelAnimation {
                    NumberAnimation { target: win; property: "extO"; to: 1; duration: Motion.fx(420); easing.type: Easing.OutCubic }
                    NumberAnimation { target: win; property: "extX"; to: 62; duration: Motion.fx(760); easing.type: Easing.OutBack; easing.overshoot: 1.5 }
                    NumberAnimation { target: win; property: "extS"; to: 1; duration: Motion.fx(760); easing.type: Easing.OutBack; easing.overshoot: 1.5 }
                    SequentialAnimation {
                        PauseAnimation { duration: Motion.fx(300) }
                        NumberAnimation { target: win; property: "cable"; to: 1; duration: Motion.fx(420); easing.type: Easing.OutCubic }
                        NumberAnimation { target: win; property: "extFill"; to: 1; duration: Motion.fx(380); easing.type: Easing.OutCubic }
                    }
                }
            }
            // Débranchement : le câble se retire, l'écran s'éteint et sort du cadre, le portable revient au centre
            SequentialAnimation {
                id: animUnplug
                PauseAnimation { duration: Motion.fx(150) }
                ParallelAnimation {
                    NumberAnimation { target: win; property: "cable"; to: 0; duration: Motion.fx(350); easing.type: Easing.InCubic }
                    SequentialAnimation {
                        PauseAnimation { duration: Motion.fx(250) }
                        ParallelAnimation {
                            NumberAnimation { target: win; property: "extO"; to: 0; duration: Motion.fx(500); easing.type: Easing.InQuad }
                            NumberAnimation { target: win; property: "extX"; to: 140; duration: Motion.fx(520); easing.type: Easing.InBack; easing.overshoot: 1.2 }
                            NumberAnimation { target: win; property: "extS"; to: 0.75; duration: Motion.fx(520); easing.type: Easing.InCubic }
                            NumberAnimation { target: win; property: "intX"; to: 0; duration: Motion.fx(700); easing.type: Easing.OutBack; easing.overshoot: 1.1 }
                        }
                    }
                }
            }

            // ── Lueur du bord bas + balayage
            Rectangle {
                anchors.left: parent.left; anchors.right: parent.right; anchors.bottom: parent.bottom
                height: Math.min(parent.height * 0.22, 240)
                opacity: win.glow
                gradient: Gradient {
                    GradientStop { position: 0; color: "transparent" }
                    GradientStop { position: 1; color: Qt.alpha(Dyn.primary, 0.22) }
                }
            }
            Item {
                id: sweepBox
                anchors.left: parent.left; anchors.right: parent.right; anchors.bottom: parent.bottom
                height: 4
                clip: true
                Rectangle {
                    id: sweepBar
                    readonly property real full: sweepBox.width
                    height: parent.height
                    width: win.sweepDir === 0 ? full * win.sweepT : full * 0.38
                    x: win.sweepDir === 0 ? (full - width) / 2
                       : (win.sweepDir > 0 ? -width + (full + width) * win.sweepT : full - (full + width) * win.sweepT)
                    opacity: 1 - win.sweepT * 0.75
                    gradient: Gradient {
                        orientation: Gradient.Horizontal
                        GradientStop { position: 0; color: "transparent" }
                        GradientStop { position: 0.5; color: Dyn.primary }
                        GradientStop { position: 1; color: "transparent" }
                    }
                }
            }

            // ── Ondes
            Repeater {
                model: 2
                delegate: Rectangle {
                    id: ring
                    required property int index
                    readonly property real t: index === 0 ? win.ringA : win.ringB
                    anchors.centerIn: parent
                    width: 160; height: 160; radius: 80
                    color: "transparent"
                    border.width: 2
                    border.color: Dyn.primary
                    scale: 0.5 + t * 4.2
                    opacity: t <= 0 ? 0 : (1 - t) * 0.5
                }
            }

            // ── Carte centrale
            Rectangle {
                id: card
                anchors.centerIn: parent
                width: 340; height: 206
                radius: 30
                scale: 0.84 + 0.16 * win.cardIn
                opacity: Math.min(1, win.cardIn * 1.6)
                transform: Translate { y: (1 - win.cardIn) * 14 }
                gradient: Gradient {
                    GradientStop { position: 0; color: Ui.cardGlassTop }
                    GradientStop { position: 1; color: Ui.cardGlassBot }
                }
                border.width: 1
                border.color: Qt.alpha(Dyn.primary, 0.35)

                // petit reflet en haut
                Rectangle {
                    anchors.top: parent.top; anchors.horizontalCenter: parent.horizontalCenter
                    anchors.topMargin: 1
                    width: parent.width - 60; height: 2; radius: 1
                    color: Qt.alpha(Theme.cream, 0.22)
                }

                Item {
                    id: stage
                    anchors.top: parent.top; anchors.topMargin: 22
                    anchors.horizontalCenter: parent.horizontalCenter
                    width: parent.width - 40; height: 92
                    clip: false

                    // câble entre les deux écrans
                    Rectangle {
                        readonly property real a: stage.width / 2 + win.intX + 26
                        readonly property real b: stage.width / 2 + win.extX - 34
                        x: a; y: stage.height - 22
                        width: Math.max(0, (b - a) * win.cable); height: 3; radius: 1.5
                        color: Dyn.primary
                        opacity: win.cable * Math.min(win.intO, win.extO) * 0.9
                    }

                    // ── portable
                    Item {
                        x: stage.width / 2 + win.intX - width / 2
                        y: stage.height - height - 8
                        width: 78; height: 62
                        opacity: win.intO
                        scale: win.intS
                        transformOrigin: Item.Bottom
                        Rectangle {
                            id: lap
                            width: 66; height: 44; radius: 7
                            anchors.horizontalCenter: parent.horizontalCenter
                            color: Qt.alpha(Dyn.primary, 0.10 + win.intFill * 0.30)
                            border.width: 2; border.color: Theme.cream
                            Rectangle { x: 7; y: 8; width: 26; height: 5; radius: 2.5; color: Qt.alpha(Theme.cream, 0.55) }
                            Rectangle { x: 7; y: 18; width: 40; height: 5; radius: 2.5; color: Qt.alpha(Theme.cream, 0.35) }
                            Rectangle { x: 7; y: 28; width: 18; height: 5; radius: 2.5; color: Qt.alpha(Theme.cream, 0.35) }
                        }
                        Rectangle { anchors.horizontalCenter: parent.horizontalCenter; y: 48; width: 78; height: 5; radius: 2.5; color: Theme.cream }
                    }

                    // ── écran externe
                    Item {
                        x: stage.width / 2 + win.extX - width / 2
                        y: stage.height - height - 8
                        width: 88; height: 70
                        opacity: win.extO
                        scale: win.extS
                        transformOrigin: Item.Bottom
                        Rectangle {
                            width: 88; height: 52; radius: 7
                            color: Qt.alpha(Dyn.primary, 0.10 + win.extFill * 0.34)
                            border.width: 2; border.color: Theme.cream
                            Rectangle { x: 8; y: 9; width: 30; height: 5; radius: 2.5; color: Qt.alpha(Theme.cream, 0.55) }
                            Rectangle { x: 8; y: 20; width: 50; height: 5; radius: 2.5; color: Qt.alpha(Theme.cream, 0.35) }
                            Rectangle { x: 8; y: 31; width: 22; height: 5; radius: 2.5; color: Qt.alpha(Theme.cream, 0.35) }
                        }
                        Rectangle { anchors.horizontalCenter: parent.horizontalCenter; y: 52; width: 8; height: 9; color: Theme.cream }
                        Rectangle { anchors.horizontalCenter: parent.horizontalCenter; y: 61; width: 36; height: 5; radius: 2.5; color: Theme.cream }
                    }

                    // fenêtre qui passe d'un écran à l'autre (mode étendu)
                    Rectangle {
                        visible: win.winT >= 0
                        width: 20; height: 14; radius: 4
                        color: Dyn.primary
                        x: stage.width / 2 + win.intX + 16 + (win.extX - win.intX - 32) * win.winT - width / 2
                        y: stage.height - 8 - 70 + 24 - Math.sin(win.winT * Math.PI) * 14
                        opacity: Math.sin(Math.max(0, Math.min(1, win.winT)) * Math.PI) * 1.2
                    }
                }

                Text {
                    anchors.horizontalCenter: parent.horizontalCenter
                    anchors.top: stage.bottom; anchors.topMargin: 10
                    text: root.titles[win.shownKind] || ""
                    color: Theme.cream
                    font.family: Theme.font; font.pixelSize: 17; font.weight: Font.Bold
                }
                Text {
                    anchors.horizontalCenter: parent.horizontalCenter
                    anchors.bottom: parent.bottom; anchors.bottomMargin: 16
                    width: parent.width - 36
                    horizontalAlignment: Text.AlignHCenter
                    elide: Text.ElideRight
                    text: win.shownKind === "plug" && root.detail.length ? root.detail : (root.subs[win.shownKind] || "")
                    color: Theme.subtle
                    font.family: Theme.font; font.pixelSize: 12
                }
            }
        }
    }
}
