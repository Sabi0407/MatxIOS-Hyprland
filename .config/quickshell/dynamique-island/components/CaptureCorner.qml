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
    readonly property real gap: floating && win.screen ? 8 * Flags.gapFor(win.screen.name) * (win.screen.height / 1080) * Flags.scaleFor(win.screen.name) : 0

    /** Adaptation à la largeur de l'écran : au-delà de la place disponible, la carte se réduit (jamais en dessous de 60 %). */
    readonly property real fit: win.screen ? Math.max(0.6, Math.min(1, (win.screen.width / 2 - 400) / Math.max(1, card.width))) : 1

    readonly property bool pinned: DockPins.capture
    property bool open: false
    /** Choix du mode de capture affiché dans la carte. */
    property bool picking: false
    /** Retardateur avant la capture, en secondes (0 = tout de suite). */
    property int delaySec: 0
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
            glassFill: DockPins.fillLeft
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
        readonly property bool shown: win.rec && win.wanted && win.fullscreenHere
        anchors.left: parent.left
        anchors.leftMargin: Math.max(8, win.gap)
        anchors.bottom: parent.bottom
        anchors.bottomMargin: win.open ? (win.floating ? 64 + 2 * win.gap : 64) : (win.pinned ? 56 * DockPins.zoomFor(win.screen) + win.gap + 8 : Math.max(8, win.gap))
        Behavior on anchors.bottomMargin { NumberAnimation { duration: Motion.fast; easing.type: Easing.OutCubic } }
        width: recRow.implicitWidth + 32
        // Même hauteur que l'île au repos.
        height: win.screen ? 38 * (win.screen.height / 1080) * Flags.scaleFor(win.screen.name) : 38
        radius: height / 2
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
            RollText {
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
                font.pixelSize: 11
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

    // ── Tuile (la même que sur le dock) : icône seule, nom en info-bulle
    component CornerButton: Item {
        id: btn
        property string glyph: ""
        property string label: ""
        property color tint: Theme.cream
        property bool filled: false
        property bool active: false
        signal activated()
        width: 40
        height: 40

        // Les boutons arrivent un par un, sans rebond.
        property int order: Positioner.index
        property real appear: 0
        property real press: ma.pressed ? 0.92 : (ma.containsMouse ? 1.07 : 1)
        scale: appear * press
        Behavior on press { NumberAnimation { duration: Motion.ms(160); easing.type: Easing.OutCubic } }
        opacity: Math.min(1, appear * 1.4)
        z: ma.containsMouse ? 3 : 0
        Connections {
            target: win
            function onOpenChanged() { if (win.open) popAnim.restart(); else { popAnim.stop(); btn.appear = 0; } }
        }
        Component.onCompleted: if (win.open) btn.appear = 1
        SequentialAnimation {
            id: popAnim
            PropertyAction { target: btn; property: "appear"; value: 0 }
            PauseAnimation { duration: Motion.ms(90 + btn.order * 50) }
            NumberAnimation { target: btn; property: "appear"; to: 1; duration: Motion.ms(300); easing.type: Easing.OutCubic }
        }
        Rectangle {
            anchors.fill: parent
            radius: 14
            color: btn.filled ? Qt.alpha(Theme.stateBad, 0.30) : btn.active ? Ui.deepOn : (ma.containsMouse || ma.pressed ? Ui.tileOn : Ui.tileOff)
            Behavior on color { ColorAnimation { duration: Motion.fast } }
        }
        GlyphIcon {
            forceMaterial: true
            anchors.centerIn: parent
            width: 18; height: 18
            name: btn.glyph
            color: btn.filled ? Theme.stateBad : btn.active ? Theme.vermLit : btn.tint
            stroke: 1.8
        }
        MouseArea {
            id: ma
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: btn.activated()
        }
        DockTip {
            visible: ma.containsMouse
            anchors.bottom: parent.top
            anchors.bottomMargin: 14
            // Centrée sur le bouton, sans sortir de l'écran à gauche.
            x: Math.max(-btn.x - 8, (btn.width - width) / 2)
            text: btn.label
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
        color: DockPins.fillLeft
        border.width: 0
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
            width: (win.picking ? modes.implicitWidth : row.implicitWidth) + 16
            Behavior on width { NumberAnimation { duration: Motion.morph; easing.type: Motion.easeMorph; easing.bezierCurve: Motion.morphCurve } }
            height: 56
            anchors.left: parent.left
            // En Barre : collé au coin bas gauche ; en « Complet » : détaché des bords et arrondi partout (voir floating).
            anchors.leftMargin: win.gap
            anchors.bottom: parent.bottom
            anchors.bottomMargin: win.open ? win.gap : -(height + 4)
            Behavior on anchors.bottomMargin { NumberAnimation { duration: win.open ? 420 : 260; easing.type: win.open ? Easing.OutQuart : Easing.InCubic } }
            opacity: win.open ? 1 : 0
            Behavior on opacity { NumberAnimation { duration: Motion.fast } }
            // La carte se déploie depuis le coin, avec la courbe de l'île (sans rebond).
            transformOrigin: Item.BottomLeft
            scale: (win.open ? 1 : 0.55) * win.fit
            Behavior on scale { NumberAnimation { duration: win.open ? Motion.morph : Motion.ms(240); easing.type: Motion.easeMorph; easing.bezierCurve: Motion.morphCurve } }
            radius: 28
            topLeftRadius: win.floating ? 28 : 0
            topRightRadius: 28
            bottomLeftRadius: win.floating ? 28 : 0
            bottomRightRadius: win.floating ? 28 : 0
            color: Ui.material ? Ui.surface : Theme.cardTop
            gradient: Ui.liquid ? leftFill : null
            border.width: 0
            Gradient {
                id: leftFill
                GradientStop { position: 0; color: Ui.cornerGlass(Flags.opaqueLeft, false) }
                GradientStop { position: 1; color: Ui.cornerGlass(Flags.opaqueLeft, true) }
            }

            Row {
                id: row
                anchors.centerIn: parent
                spacing: 8
                opacity: win.picking ? 0 : 1
                visible: opacity > 0.01
                Behavior on opacity { NumberAnimation { duration: Motion.ms(140) } }

                CornerButton {
                    glyph: "camera"
                    label: "Capture"
                    onActivated: win.picking = true
                }
                CornerButton {
                    glyph: win.rec ? "close" : "record"
                    label: win.rec ? "Arrêter" : "Enregistrer"
                    filled: win.rec
                    onActivated: {
                        win.open = false;
                        win.ipc("quickRecord");
                    }
                }
            }

            // ── Choix du mode de capture : la carte s'élargit pour l'accueillir
            Row {
                id: modes
                anchors.centerIn: parent
                spacing: 8
                opacity: win.picking ? 1 : 0
                visible: opacity > 0.01
                enabled: win.picking
                Behavior on opacity { NumberAnimation { duration: Motion.ms(140) } }

                CornerButton {
                    glyph: "chevron-left"
                    label: "Retour"
                    onActivated: win.picking = false
                }
                CornerButton {
                    glyph: "cursor"
                    label: "Sélection"
                    onActivated: { win.open = false; Shot.capture("region", win.delaySec); }
                }
                CornerButton {
                    glyph: "app-window"
                    label: "Fenêtre"
                    onActivated: { win.open = false; Shot.capture("window", win.delaySec); }
                }
                CornerButton {
                    glyph: "monitor"
                    label: "Écran"
                    onActivated: { win.open = false; Shot.capture("screen", win.delaySec); }
                }
                CornerButton {
                    glyph: "stopwatch"
                    label: win.delaySec > 0 ? "Retardateur : 3 secondes" : "Retardateur : non"
                    active: win.delaySec > 0
                    onActivated: win.delaySec = win.delaySec > 0 ? 0 : 3
                }
            }
        }
    }
}
