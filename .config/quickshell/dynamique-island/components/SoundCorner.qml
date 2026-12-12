pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Wayland
import Quickshell.Io
import Quickshell.Hyprland
import Quickshell.Services.Pipewire
import "../Singletons"

/**
 * Coin du son en bas à droite (pendant du coin capture en bas à gauche) : au survol, une seule carte avec le volume, la
 * luminosité du portable et de l'écran externe, et le volume de chaque appli. Suit le dock du bas (activé, ouverture au
 * survol, plein écran, taille). Clic sur une icône : muet. Molette sur une ligne : réglage fin.
 * Raccourci : qs -p ~/.config/quickshell/dynamique-island ipc call son toggle
 */
PanelWindow {
    id: win

    readonly property bool wanted: Flags.bottomDock
    readonly property string home: Quickshell.env("HOME")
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
    readonly property bool enabledCorner: wanted && (!fullscreenHere || kbOpen || !Flags.dockHideFullscreen)
    readonly property bool floating: DockPins.floating
    readonly property real lift: DockPins.lift(win.screen)
    readonly property real gap: floating && win.screen ? 0 * Flags.gapFor(win.screen.name) * (win.screen.height / 1080) * Flags.scaleFor(win.screen.name) : 0
    readonly property real zoom: DockPins.zoomFor(win.screen)
    readonly property bool pinned: DockPins.sound

    // ── Volume (PipeWire) et luminosité
    readonly property var sink: Pipewire.defaultAudioSink
    PwObjectTracker { objects: win.sink ? [win.sink] : [] }
    readonly property bool hasAudio: sink !== null && sink.audio !== null
    readonly property bool muted: hasAudio ? sink.audio.muted : false
    readonly property real volume: hasAudio ? Math.max(0, Math.min(1, sink.audio.volume)) : 0
    readonly property string levelGlyph: (muted || volume < 0.005) ? "speaker-off" : (volume < 0.5 ? "speaker-low" : "speaker")
    function setVolume(v) {
        if (!win.hasAudio) return;
        win.sink.audio.muted = false;
        win.sink.audio.volume = Math.max(0, Math.min(1, v));
    }
    function setBrightness(v) { Devices.setBacklight(Math.round(Math.max(0.01, Math.min(1, v)) * 100)); }

    // ── Ouverture : au survol du coin ; reste ouverte tant qu'un curseur est tenu.
    property bool open: false
    property bool kbOpen: false
    property bool held: false
    function hold(down) { win.held = down; if (!down && !zoneHover.hovered && !win.kbOpen) closeTimer.restart(); }
    onEnabledCornerChanged: if (!enabledCorner) { open = false; kbOpen = false; }
    Timer { id: closeTimer; interval: Math.max(300, Flags.dockCloseDelay); onTriggered: if (!win.kbOpen && !win.held) win.open = false }

    IpcHandler {
        target: "son"
        function toggle(): void {
            if (!win.wanted) return;
            win.kbOpen = !win.open;
            win.open = !win.open;
        }
    }

    // Suit l'écran qui a le focus (portable ou externe), comme le dock.
    screen: pinned ? DockPins.screen : (Quickshell.screens.find(function (sc) { return sc.name === FocusMon.name; }) || Quickshell.screens[0])
    visible: wanted && FocusMon.settled
    color: "transparent"
    exclusionMode: ExclusionMode.Ignore
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.namespace: "dynamique-island-soundcorner"
    WlrLayershell.keyboardFocus: WlrKeyboardFocus.None
    anchors { bottom: true; right: true }
    implicitWidth: 640
    implicitHeight: 760

    mask: Region {
        item: win.enabledCorner ? (win.open ? zone : (win.pinned ? capsule : peek)) : null
    }

    // ── Zone de survol du bord bas, à droite
    Item {
        id: peek
        anchors.right: parent.right
        anchors.bottom: parent.bottom
        width: 170
        height: 14 + win.lift
        HoverHandler {
            enabled: win.enabledCorner && Flags.dockOpenOnHover
            onHoveredChanged: if (hovered) { closeTimer.stop(); win.open = true; }
        }
        DockHandle {
            anchors.right: parent.right
            anchors.rightMargin: win.lift
            anchors.bottom: parent.bottom
            anchors.bottomMargin: win.lift
            side: "right"
            width: 96
            shown: win.enabledCorner && !win.open && !win.pinned
        }
        // Clic sur la bordure : ouvre, et reste ouvert jusqu'à ce que la souris quitte la carte.
        MouseArea {
            anchors.fill: parent
            cursorShape: Qt.PointingHandCursor
            enabled: win.enabledCorner && !win.open
            onClicked: { closeTimer.stop(); win.open = true; }
        }
    }

    // ── Une ligne de curseur Material (icône, piste, valeur)
    component LevelRow: Item {
        id: lr
        property string glyph: ""
        property string glyphOff: ""
        property bool off: false
        property real value: 0
        signal moved(real v)
        signal iconClicked()
        width: parent ? parent.width : 0
        height: 42

        Rectangle {
            id: iconBtn
            anchors.left: parent.left
            anchors.verticalCenter: parent.verticalCenter
            width: 34; height: 34; radius: 17
            color: Ui.liquid ? (iconMa.containsMouse ? Ui.tileOffHover : Ui.tileOff) : (iconMa.containsMouse ? Ui.tonalHover : Ui.tonal)
            border.width: Ui.liquid ? 1 : 0
            border.color: Ui.tileEdge
            GlyphIcon {
                forceMaterial: true
                anchors.centerIn: parent
                width: 19; height: 19
                name: lr.off && lr.glyphOff !== "" ? lr.glyphOff : lr.glyph
                color: lr.off ? Theme.subtle : Theme.cream
                stroke: 1.8
            }
            MouseArea { id: iconMa; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: lr.iconClicked() }
        }
        Item {
            id: slider
            anchors.left: iconBtn.right
            anchors.leftMargin: 14
            anchors.right: parent.right
            anchors.rightMargin: 4
            anchors.verticalCenter: parent.verticalCenter
            height: 36
            readonly property real shown: dragMa.pressed ? dragMa.dragValue : lr.value
            SliderTrack { value: slider.shown; off: lr.off; pressed: dragMa.pressed; trackH: 16; handleH: 34 }
            MouseArea {
                id: dragMa
                anchors.fill: parent
                property real dragValue: 0
                cursorShape: Qt.PointingHandCursor
                function upd(mx) { dragValue = Math.max(0, Math.min(1, mx / slider.width)); lr.moved(dragValue); }
                onPressed: (m) => upd(m.x)
                onPressedChanged: win.hold(pressed)
                onPositionChanged: (m) => { if (pressed) upd(m.x); }
            }
        }
        WheelHandler { onWheel: (e) => lr.moved(Math.max(0, Math.min(1, lr.value + (e.angleDelta.y > 0 ? 0.05 : -0.05)))) }
    }

    // ── Une appli qui joue du son : logo, nom, curseur fin, pourcentage ; clic sur le logo = muet.
    component AppLevel: Item {
        id: al
        required property var node
        readonly property real vol: al.node && al.node.audio ? Math.max(0, Math.min(1, al.node.audio.volume)) : 0
        readonly property bool silent: al.node && al.node.audio ? (al.node.audio.muted || al.vol < 0.005) : true
        readonly property string iconSrc: AudioApps.icon(al.node)
        width: parent ? parent.width : 0
        height: 34

        Rectangle {
            id: aIcon
            anchors.left: parent.left
            anchors.verticalCenter: parent.verticalCenter
            width: 28; height: 28; radius: 14
            color: Ui.liquid ? (aIconMa.containsMouse ? Ui.tileOffHover : Ui.tileOff) : (aIconMa.containsMouse ? Ui.tonalHover : Ui.tonal)
            border.width: Ui.liquid ? 1 : 0
            border.color: Ui.tileEdge
            opacity: al.silent ? 0.55 : 1
            Image {
                anchors.centerIn: parent
                width: 18; height: 18
                visible: al.iconSrc !== ""
                source: al.iconSrc
                sourceSize: Qt.size(48, 48)
                fillMode: Image.PreserveAspectFit
                smooth: true
            }
            GlyphIcon {
                forceMaterial: true
                anchors.centerIn: parent
                width: 16; height: 16
                visible: al.iconSrc === ""
                name: al.silent ? "speaker-off" : "speaker"
                color: Theme.cream
                stroke: 1.8
            }
            MouseArea { id: aIconMa; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: if (al.node && al.node.audio) al.node.audio.muted = !al.node.audio.muted }
        }
        Text {
            id: aName
            anchors.left: aIcon.right
            anchors.leftMargin: 10
            anchors.verticalCenter: parent.verticalCenter
            width: 112
            elide: Text.ElideRight
            text: AudioApps.name(al.node)
            color: al.silent ? Theme.faint : Theme.cream
            font.family: Theme.font; font.pixelSize: 13; font.weight: Font.DemiBold
        }
        Item {
            id: aSlider
            anchors.left: aName.right
            anchors.leftMargin: 8
            anchors.right: parent.right
            anchors.rightMargin: 4
            anchors.verticalCenter: parent.verticalCenter
            height: 30
            readonly property real shown: aMa.pressed ? aMa.dragValue : al.vol
            SliderTrack { value: aSlider.shown; off: al.silent; pressed: aMa.pressed; trackH: 11; handleH: 26 }
            MouseArea {
                id: aMa
                anchors.fill: parent
                property real dragValue: 0
                cursorShape: Qt.PointingHandCursor
                function upd(mx) {
                    dragValue = Math.max(0, Math.min(1, mx / aSlider.width));
                    if (al.node && al.node.audio) { al.node.audio.muted = false; al.node.audio.volume = dragValue; }
                }
                onPressed: (m) => upd(m.x)
                onPressedChanged: win.hold(pressed)
                onPositionChanged: (m) => { if (pressed) upd(m.x); }
            }
        }
        WheelHandler { onWheel: (e) => { if (al.node && al.node.audio) { al.node.audio.muted = false; al.node.audio.volume = Math.max(0, Math.min(1, al.vol + (e.angleDelta.y > 0 ? 0.05 : -0.05))); } } }
    }

    // Masquage automatique coupé : une petite capsule reste affichée, la carte s'ouvre à son survol.
    Rectangle {
        id: capsule
        anchors.right: parent.right
        anchors.rightMargin: win.gap
        anchors.bottom: parent.bottom
        anchors.bottomMargin: win.gap
        width: 128
        height: 56
        radius: 28
        topLeftRadius: 28
        topRightRadius: win.floating ? 28 : 0
        bottomLeftRadius: win.floating ? 28 : 0
        bottomRightRadius: win.floating ? 28 : 0
        transformOrigin: Item.BottomRight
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
        WheelHandler { onWheel: (e) => win.setVolume(win.volume + (e.angleDelta.y > 0 ? 0.05 : -0.05)) }
        // Style Android : icône dans une pastille ronde tonale, qui change selon le niveau (muet, bas, normal), puis le pourcentage.
        Row {
            anchors.centerIn: parent
            spacing: 10
            Rectangle {
                anchors.verticalCenter: parent.verticalCenter
                width: 40; height: 40; radius: 20
                color: Ui.liquid ? Ui.tileOff : Ui.tonal
                border.width: Ui.liquid ? 1 : 0
                border.color: Ui.tileEdge
                GlyphIcon {
                    forceMaterial: true
                    anchors.centerIn: parent
                    width: 22; height: 22
                    name: win.levelGlyph
                    color: win.muted ? Theme.subtle : Theme.cream
                    stroke: 1.8
                }
            }
            Text {
                anchors.verticalCenter: parent.verticalCenter
                text: Math.round(win.volume * 100) + " %"
                color: Theme.cream
                font.family: Theme.font
                font.pixelSize: 14
                font.weight: Font.DemiBold
                font.features: { "tnum": 1 }
            }
        }
    }

    // ── Carte ouverte
    Item {
        id: zone
        anchors.right: parent.right
        anchors.bottom: parent.bottom
        width: card.width * win.zoom + win.gap
        height: card.height * win.zoom + win.gap
        HoverHandler {
            id: zoneHover
            enabled: win.open
            onHoveredChanged: { if (hovered) { closeTimer.stop(); win.kbOpen = false; } else closeTimer.restart(); }
        }

        Rectangle {
            id: card
            width: 400
            height: rows.implicitHeight + 36
            Behavior on height { NumberAnimation { duration: Motion.fast; easing.type: Easing.OutCubic } }
            anchors.right: parent.right
            anchors.rightMargin: win.gap
            anchors.bottom: parent.bottom
            anchors.bottomMargin: win.open ? win.gap : -(height + 4)
            Behavior on anchors.bottomMargin { NumberAnimation { duration: win.open ? 420 : 260; easing.type: win.open ? Easing.OutQuart : Easing.InCubic } }
            opacity: win.open ? 1 : 0
            Behavior on opacity { NumberAnimation { duration: Motion.fast } }
            // La carte se déploie depuis le coin bas droit, avec un léger rebond (comme le coin capture).
            transformOrigin: Item.BottomRight
            scale: (win.open ? 1 : 0.55) * win.zoom
            Behavior on scale { NumberAnimation { duration: win.open ? 520 : 240; easing.type: win.open ? Easing.OutBack : Easing.InCubic; easing.overshoot: 1.4 } }
            radius: 32
            topLeftRadius: 32
            topRightRadius: win.floating ? 32 : 0
            bottomLeftRadius: win.floating ? 32 : 0
            bottomRightRadius: win.floating ? 32 : 0
            color: Ui.material ? Ui.surface : Theme.cardTop
            gradient: Ui.material ? null : cardFill
            border.width: 1
            border.color: Ui.liquid && win.floating ? "transparent" : Ui.edge
            Gradient {
                id: cardFill
                GradientStop { position: 0; color: Ui.cardGlassTop }
                GradientStop { position: 1; color: Ui.cardGlassBot }
            }
            GlassRim { visible: Ui.liquid && win.floating && width > 8 && height > 8 }

            Column {
                id: rows
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.top: parent.top
                anchors.margins: 18
                spacing: 6

                LevelRow {
                    visible: win.hasAudio
                    glyph: win.levelGlyph
                    glyphOff: "speaker-off"
                    off: win.muted || win.volume < 0.005
                    value: win.volume
                    onMoved: (v) => win.setVolume(v)
                    onIconClicked: Quickshell.execDetached([win.home + "/.config/Scripts/system/appareils/toggle_output_mute.sh"])
                }
                LevelRow {
                    visible: Backlight.present
                    // Écran externe branché : l'icône du portable évite de confondre les deux lignes ; seul, il garde le soleil.
                    glyph: Displays.connected ? "computer" : "sun"
                    value: Backlight.brightness
                    onMoved: (v) => win.setBrightness(v)
                }
                // Écran externe (DDC/CI, ddcutil) : seulement s'il est branché et répond.
                LevelRow {
                    visible: ExtBrightness.ready
                    glyph: "monitor"
                    value: ExtBrightness.value
                    onMoved: (v) => ExtBrightness.setValue(v)
                }
                Rectangle {
                    visible: AudioApps.apps.length > 0
                    width: parent.width
                    height: 1
                    color: Ui.material ? Ui.tonal : (Ui.liquid ? Ui.tileEdge : Ui.edge)
                }
                Repeater {
                    model: win.open ? AudioApps.apps : []
                    delegate: AppLevel { required property var modelData; node: modelData }
                }
            }
        }
    }
}
