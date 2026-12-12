pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Wayland
import Quickshell.Hyprland
import "../Singletons"

/**
 * Coin de capture du bas à gauche de la Barre fine, façon Cadre (boutons ronds avec leur étiquette) mais branché sur les
 * fonctions de l'île : un petit contour au bord bas s'ouvre au survol avec
 *  - CAPTURE : ouvre le choix du mode, comme le Cadre — SÉLECTION (zone au cadre), FENÊTRE ou ÉCRAN entier — puis lance
 *    HyprQuickShot (comme Super+S) dans ce mode (Shot.capture) ;
 *  - ENREG. : l'enregistrement vidéo de l'île (sélecteur de source ; ipc quickRecord) — devient STOP pendant l'enregistrement.
 * Pendant un enregistrement (ou son compte à rebours), une pastille rouge « ● 0:42 » reste visible au bord : un clic arrête.
 * Désactivé en plein écran (sauf pendant un enregistrement). Réglage : Réglages › Apparence › Dynamic Island › Comportement › Capture d'écran en bas.
 */
PanelWindow {
    id: win

    readonly property bool wanted: Flags.captureCorner
    readonly property string island: Quickshell.env("HOME") + "/.config/quickshell/dynamique-island"

    readonly property bool fullscreenHere: {
        var mons = Hyprland.monitors.values;
        for (var i = 0; i < mons.length; i++) {
            if (win.screen && mons[i].name === win.screen.name) {
                var ws = mons[i].activeWorkspace;
                var o = ws ? ws.lastIpcObject : null;
                return o ? !!o.hasfullscreen : false;
            }
        }
        return false;
    }
    readonly property bool rec: ScreenRec.recording || ScreenRec.counting
    readonly property bool enabledCorner: wanted && (!fullscreenHere || rec)

    function fmtTime(sec) {
        var m = Math.floor(sec / 60), s = sec % 60;
        return m + ":" + (s < 10 ? "0" + s : s);
    }
    function ipc(fn) {
        Quickshell.execDetached(["qs", "-p", win.island, "ipc", "call", "dynamique-island", fn, win.screen ? win.screen.name : ""]);
    }

    /** Dynamic « Complet » : même forme que l'île du haut (détachée du bord, même marge, arrondie partout). En Barre : collée au bord. */
    readonly property bool floating: DockPins.floating
    readonly property real lift: DockPins.lift(win.screen)
    readonly property real gap: floating && win.screen ? 0 * Flags.gapFor(win.screen.name) * (win.screen.height / 1080) * Flags.scaleFor(win.screen.name) : 0

    /** Adaptation à la largeur de l'écran : au-delà de la place disponible, la carte se réduit (jamais en dessous de 60 %). */
    readonly property real fit: win.screen ? Math.max(0.6, Math.min(1, (win.screen.width / 2 - 400) / Math.max(1, card.width))) : 1

    readonly property bool pinned: DockPins.capture
    property bool open: false
    /** Choix du mode de capture affiché dans la carte. */
    property bool picking: false
    onOpenChanged: if (!open) picking = false
    onEnabledCornerChanged: if (!enabledCorner) { open = false; picking = false; }

    // Suit l'écran qui a le focus (portable ou externe) : le dock et les coins apparaissent là où vous travaillez.
    screen: pinned ? DockPins.screen : (Quickshell.screens.find(function (sc) { return sc.name === FocusMon.name; }) || Quickshell.screens[0])
    visible: wanted && FocusMon.settled
    color: "transparent"
    exclusionMode: ExclusionMode.Ignore
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.namespace: "dynamique-island-capturecorner"
    WlrLayershell.keyboardFocus: WlrKeyboardFocus.None
    anchors { bottom: true; left: true }
    implicitWidth: 440
    implicitHeight: 144

    mask: Region {
        item: win.enabledCorner ? (win.open ? zone : (win.pinned ? capsule : peek)) : null
        Region { item: recPill.shown ? recPill : null }
    }

    Timer { id: closeTimer; interval: 420; onTriggered: win.open = false }

    // ── Zone de survol du bord bas, à gauche
    Item {
        id: peek
        anchors.left: parent.left
        anchors.bottom: parent.bottom
        width: 130
        height: 14 + win.lift
        HoverHandler {
            enabled: win.enabledCorner
            onHoveredChanged: if (hovered) { closeTimer.stop(); win.open = true; }
        }
        // Au repos : la forme du coin ; elle s'efface pendant un enregistrement (la pastille rouge prend sa place).
        DockHandle {
            anchors.left: parent.left
            anchors.leftMargin: win.lift
            anchors.bottom: parent.bottom
            anchors.bottomMargin: win.lift
            side: "left"
            width: 80
            shown: win.enabledCorner && !win.open && !win.rec && !win.pinned
        }
        MouseArea {
            anchors.fill: parent
            cursorShape: Qt.PointingHandCursor
            enabled: win.enabledCorner && !win.open
            onClicked: { closeTimer.stop(); win.open = true; }
        }
    }

    // ── Pastille d'enregistrement (visible tant qu'on enregistre)
    Rectangle {
        id: recPill
        readonly property bool shown: win.rec && win.wanted
        anchors.left: parent.left
        anchors.leftMargin: 16
        anchors.bottom: parent.bottom
        anchors.bottomMargin: win.open ? (win.floating ? 92 + win.gap : 76) : (win.pinned ? 56 * DockPins.zoomFor(win.screen) + win.gap + 8 : 8)
        Behavior on anchors.bottomMargin { NumberAnimation { duration: Motion.fast; easing.type: Easing.OutCubic } }
        width: recRow.implicitWidth + 24
        height: 30
        radius: 16
        visible: opacity > 0.01
        opacity: shown ? 1 : 0
        Behavior on opacity { NumberAnimation { duration: Motion.fast } }
        color: Qt.alpha(Theme.stateBad, 0.92)
        Row {
            id: recRow
            anchors.centerIn: parent
            spacing: 7
            Rectangle {
                width: 8; height: 8; radius: 4
                anchors.verticalCenter: parent.verticalCenter
                color: "white"
                SequentialAnimation on opacity {
                    running: recPill.shown && !ScreenRec.paused
                    loops: Animation.Infinite
                    NumberAnimation { to: 0.3; duration: Motion.ms(600) }
                    NumberAnimation { to: 1; duration: Motion.ms(600) }
                }
            }
            Text {
                anchors.verticalCenter: parent.verticalCenter
                text: ScreenRec.counting ? String(ScreenRec.countdown) : win.fmtTime(ScreenRec.elapsed)
                color: "white"
                font.family: Theme.font
                font.pixelSize: 12
                font.weight: Font.Bold
                font.features: { "tnum": 1 }
            }
            Text {
                anchors.verticalCenter: parent.verticalCenter
                text: "STOP"
                color: "white"
                font.family: Theme.font
                font.pixelSize: 10
                font.weight: Font.Bold
                font.letterSpacing: 1.2
                opacity: 0.85
            }
        }
        MouseArea {
            anchors.fill: parent
            cursorShape: Qt.PointingHandCursor
            onClicked: { if (ScreenRec.counting) ScreenRec.cancel(); else ScreenRec.stop(); }
        }
    }

    // ── Bouton rond + étiquette (comme le Cadre)
    component CornerButton: Item {
        id: btn
        property string glyph: ""
        property string label: ""
        property color tint: Theme.cream
        property bool filled: false
        signal activated()
        width: 64
        height: 62


        // Animation façon Cadre : les boutons « popent » en cascade (rebond), le survol grossit, l'appui écrase.
        property int order: Positioner.index
        property real appear: 0
        property real pressTarget: (ma.pressed ? 0.92 : (ma.containsMouse ? 1.07 : 1))
        property real press: pressTarget
        scale: appear * press
        Behavior on press { NumberAnimation { duration: Motion.ms(160); easing.type: Easing.OutBack; easing.overshoot: 1.2 } }
        opacity: Math.min(1, appear * 1.4)
        Connections {
            target: win
            function onOpenChanged() { if (win.open) popAnim.restart(); else { popAnim.stop(); btn.appear = 0; } }
        }
        Component.onCompleted: if (win.open) btn.appear = 1
        SequentialAnimation {
            id: popAnim
            PropertyAction { target: btn; property: "appear"; value: 0 }
            PauseAnimation { duration: Motion.ms(90 + btn.order * 50) }
            NumberAnimation { target: btn; property: "appear"; to: 1; duration: Motion.ms(420); easing.type: Easing.OutBack; easing.overshoot: 1.5 }
        }
        Rectangle {
            id: disc
            anchors.horizontalCenter: parent.horizontalCenter
            anchors.top: parent.top
            width: 40; height: 40; radius: 20
            color: btn.filled ? Qt.alpha(Theme.stateBad, 0.30) : (ma.containsMouse || ma.pressed ? Ui.tileOn : Ui.tileOff)
            Behavior on color { ColorAnimation { duration: Motion.fast } }
            GlyphIcon {
                forceMaterial: true
                anchors.centerIn: parent
                width: 18; height: 18
                name: btn.glyph
                color: btn.filled ? Theme.stateBad : btn.tint
                stroke: 1.8
            }
        }
        Text {
            anchors.horizontalCenter: parent.horizontalCenter
            anchors.top: disc.bottom
            anchors.topMargin: 4
            text: btn.label
            color: btn.filled ? Theme.stateBad : Theme.subtle
            font.family: Theme.font
            font.pixelSize: 9
            font.weight: Font.Bold
            font.letterSpacing: 1
        }
        MouseArea {
            id: ma
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: btn.activated()
        }
    }

    // Masquage automatique coupé : une petite capsule reste affichée, la carte s'ouvre à son survol.
    Rectangle {
        id: capsule
        anchors.left: parent.left
        anchors.leftMargin: win.gap
        anchors.bottom: parent.bottom
        anchors.bottomMargin: win.gap
        width: 80
        height: 56
        topRightRadius: 28
        topLeftRadius: win.floating ? 28 : 0
        bottomLeftRadius: win.floating ? 28 : 0
        bottomRightRadius: win.floating ? 28 : 0
        transformOrigin: Item.BottomLeft
        scale: DockPins.zoomFor(win.screen)
        visible: win.pinned && win.enabledCorner && !win.open
        color: DockPins.fill
        border.width: 1
        border.color: Ui.liquid ? "transparent" : Ui.edge
        GlassRim {}
        HoverHandler {
            enabled: capsule.visible
            onHoveredChanged: if (hovered) { closeTimer.stop(); win.open = true; }
        }
        Row {
            anchors.centerIn: parent
            spacing: 8
            Repeater {
                model: ["camera", "record"]
                delegate: GlyphIcon {
                    required property string modelData
                    forceMaterial: true
                    width: 18; height: 18
                    name: modelData
                    color: Theme.cream
                    stroke: 1.8
                }
            }
        }
    }

    // ── Carte ouverte
    Item {
        id: zone
        // Zone de survol et de clic : la carte plus la marge jusqu'aux bords de l'écran.
        anchors.left: parent.left
        anchors.bottom: parent.bottom
        width: card.width * win.fit + win.gap
        height: card.height * win.fit + win.gap
        HoverHandler {
            enabled: win.open
            onHoveredChanged: { if (hovered) closeTimer.stop(); else closeTimer.restart(); }
        }

        Rectangle {
            id: card
            width: (win.picking ? modes.implicitWidth : row.implicitWidth) + 24
            Behavior on width { NumberAnimation { duration: Motion.fast; easing.type: Easing.OutCubic } }
            height: 84
            anchors.left: parent.left
            // En Barre : collé au coin bas gauche ; en « Complet » : détaché des bords et arrondi partout (voir floating).
            anchors.leftMargin: win.gap
            anchors.bottom: parent.bottom
            anchors.bottomMargin: win.open ? win.gap : -(height + 4)
            Behavior on anchors.bottomMargin { NumberAnimation { duration: (win.open || win.previewing) ? 420 : 260; easing.type: (win.open || win.previewing) ? Easing.OutQuart : Easing.InCubic } }
            opacity: win.open ? 1 : 0
            Behavior on opacity { NumberAnimation { duration: Motion.fast } }
            // Effet Dynamic Island : la carte se déploie depuis le coin bas gauche, avec un léger rebond.
            transformOrigin: Item.BottomLeft
            scale: (win.open ? 1 : 0.55) * win.fit
            Behavior on scale { NumberAnimation { duration: win.open ? 520 : 240; easing.type: win.open ? Easing.OutBack : Easing.InCubic; easing.overshoot: 1.6 } }
            radius: 28
            topLeftRadius: win.floating ? 28 : 0
            topRightRadius: 28
            bottomLeftRadius: win.floating ? 28 : 0
            bottomRightRadius: win.floating ? 28 : 0
            color: Ui.material ? Ui.surface : Theme.cardTop
            border.width: 1
            border.color: Ui.edge

            Row {
                id: row
                visible: !win.picking
                anchors.centerIn: parent
                spacing: 6

                CornerButton {
                    glyph: "camera"
                    label: "CAPTURE"
                    onActivated: win.picking = true
                }
                CornerButton {
                    glyph: win.rec ? "close" : "record"
                    label: win.rec ? "STOP" : "ENREG."
                    filled: win.rec
                    onActivated: {
                        win.open = false;
                        win.ipc("quickRecord");
                    }
                }
            }

            // ── Choix du mode de capture
            Row {
                id: modes
                visible: win.picking
                anchors.centerIn: parent
                spacing: 6

                CornerButton {
                    glyph: "chevron-left"
                    label: "RETOUR"
                    width: 52
                    onActivated: win.picking = false
                }
                CornerButton {
                    glyph: "cursor"
                    label: "SÉLECTION"
                    width: 76
                    onActivated: { win.open = false; Shot.capture("region", 0); }
                }
                CornerButton {
                    glyph: "app-window"
                    label: "FENÊTRE"
                    width: 68
                    onActivated: { win.open = false; Shot.capture("window", 0); }
                }
                CornerButton {
                    glyph: "monitor"
                    label: "ÉCRAN"
                    width: 60
                    onActivated: { win.open = false; Shot.capture("screen", 0); }
                }
            }
        }
    }
}
