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
    readonly property real gap: floating && win.screen ? 8 * Flags.gapFor(win.screen.name) * (win.screen.height / 1080) * Flags.scaleFor(win.screen.name) : 0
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
    // Un seul mouvement pour toute la carte : ouverture avec rebond, fermeture franche sans rebond.
    readonly property int openMs: Motion.ms(460)
    readonly property int closeMs: Motion.ms(240)
    readonly property real bounce: Flags.reduceMotion ? 0 : 1.3
    // Butée élastique, la même que la capsule OSD : à 0 % ou au maximum, la carte s'étire puis revient.
    property real stretch: 0
    function atEnd(v) { return v >= 0.995 || v <= 0.015; }
    function bump() { if (!Flags.reduceMotion) bumpAnim.restart(); }
    SequentialAnimation {
        id: bumpAnim
        NumberAnimation { target: win; property: "stretch"; to: 0.07; duration: Motion.ms(110); easing.type: Easing.OutCubic }
        NumberAnimation { target: win; property: "stretch"; to: 0; duration: Motion.ms(360); easing.type: Easing.OutBack; easing.overshoot: 3 }
    }
    // Touches du clavier : le volume général change sans passer par les curseurs.
    Connections {
        target: win.hasAudio ? win.sink.audio : null
        function onVolumesChanged() { if (win.atEnd(win.sink.audio.volume)) win.bump(); }
    }
    // Sorties audio (haut-parleurs, HDMI, casque Bluetooth…) : le sélecteur ne s'affiche que s'il y en a plusieurs.
    readonly property var sinks: Pipewire.nodes.values.filter(function (n) { return n && n.audio && n.isSink && !n.isStream; })
    PwObjectTracker { objects: win.sinks }
    function sinkGlyph(n) {
        var s = ((n.name || "") + " " + (n.description || "")).toLowerCase();
        if (s.indexOf("bluez") >= 0 || s.indexOf("bluetooth") >= 0) return "bluetooth";
        if (s.indexOf("hdmi") >= 0 || s.indexOf("displayport") >= 0) return "monitor";
        if (s.indexOf("casque") >= 0 || s.indexOf("headphone") >= 0 || s.indexOf("headset") >= 0) return "headphones";
        return "speaker";
    }
    function sinkLabel(n) { return (n.description || n.nickname || n.name || "").replace(/\s+(Stéréo|Stereo)(\s+\w+)?\s*$/i, ""); }
    function setBrightness(v) { Devices.setBacklight(Math.round(Math.max(0.01, Math.min(1, v)) * 100)); }

    // ── Ouverture : au survol du coin ; reste ouverte tant qu'un curseur est tenu.
    property bool open: false
    property bool kbOpen: false
    property bool held: false
    // Volumes par application : repliés par défaut, et refermés à chaque fermeture de la carte.
    property bool appsOpen: false
    onOpenChanged: if (!open) appsOpen = false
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
    implicitWidth: win.screen ? Math.min(640, win.screen.width) : 640
    implicitHeight: win.screen ? Math.min(760, win.screen.height - 20) : 760
    // Place disponible pour la carte (en unités avant zoom) : elle se rétrécit sur un petit écran ou un gros zoom.
    readonly property real cardMaxW: Math.max(260, (win.implicitWidth - win.gap - 16) / win.zoom)
    readonly property real cardMaxH: Math.max(220, (win.implicitHeight - win.gap - 16) / win.zoom)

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
            glassFill: DockPins.fillRight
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

    // Picto monochrome d'une appli (même tracé et même couleur que les boutons du dock, ex. PhoneBox), choisi d'après son nom.
    function appGlyph(n) {
        var p = n ? (n.properties || {}) : {};
        var k = ((p["application.id"] || "") + " " + (p["application.process.binary"] || "") + " " + (p["application.name"] || "") + " " + (p["application.icon-name"] || "")).toLowerCase();
        var table = [["spotify", "spotify"], ["youtube", "youtube"], ["vlc", "vlc"], ["mpv", "mpv"], ["telegram", "telegram"], ["jellyfin", "jellyfin"],
                     ["firefox", "globe"], ["brave", "globe"], ["chrom", "globe"], ["zen", "globe"], ["signal", "phone"], ["discord", "mic"], ["obs", "record"], ["game", "gamepad"], ["steam", "gamepad"]];
        for (var i = 0; i < table.length; i++) if (k.indexOf(table[i][0]) >= 0) return table[i][1];
        return "music";
    }

    // ── Une ligne de curseur Material (icône, piste, valeur)
    component LevelRow: Item {
        id: lr
        property string glyph: ""
        property string glyphOff: ""
        property bool off: false
        property bool isMuted: false
        property real value: 0
        signal moved(real v)
        signal iconClicked()
        width: parent ? parent.width : 0
        height: 42

        Rectangle {
            id: iconBtn
            scale: iconMa.pressed ? 0.86 : 1
            Behavior on scale { NumberAnimation { duration: Motion.ms(220); easing.type: Easing.OutBack; easing.overshoot: 2.4 } }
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
            anchors.right: lrPct.left
            anchors.rightMargin: 8
            anchors.verticalCenter: parent.verticalCenter
            height: 36
            readonly property real shown: dragMa.pressed ? dragMa.dragValue : lr.value
            SliderTrack { value: slider.shown; off: lr.off; pressed: dragMa.pressed; trackH: 16; handleH: 34 }
            MouseArea {
                id: dragMa
                anchors.fill: parent
                property real dragValue: 0
                cursorShape: Qt.PointingHandCursor
                function upd(mx) {
                    var v = Math.max(0, Math.min(1, mx / slider.width));
                    if (win.atEnd(v) && !win.atEnd(dragValue)) win.bump();
                    dragValue = v; lr.moved(v);
                }
                onPressed: (m) => { dragValue = lr.value; upd(m.x); }
                onPressedChanged: win.hold(pressed)
                onPositionChanged: (m) => { if (pressed) upd(m.x); }
            }
        }
        Text {
            id: lrPct
            anchors.right: parent.right
            anchors.rightMargin: 4
            anchors.verticalCenter: parent.verticalCenter
            width: 40
            horizontalAlignment: Text.AlignRight
            text: lr.off && lr.isMuted ? "Muet" : Math.round(slider.shown * 100) + " %"
            color: lr.off ? Theme.faint : Theme.cream
            font.family: Theme.font; font.pixelSize: 12; font.weight: Font.DemiBold
            font.features: { "tnum": 1 }
        }
        WheelHandler { onWheel: (e) => { var v = Math.max(0, Math.min(1, lr.value + (e.angleDelta.y > 0 ? 0.05 : -0.05))); if (win.atEnd(v)) win.bump(); lr.moved(v); } }
    }

    // ── Une appli qui joue du son : logo et curseur fin ; clic sur le logo = muet.
    component AppLevel: Item {
        id: al
        required property var node
        readonly property string iconSrc: AudioApps.icon(al.node)
        readonly property real vol: al.node && al.node.audio ? Math.max(0, Math.min(1, al.node.audio.volume)) : 0
        readonly property bool silent: al.node && al.node.audio ? (al.node.audio.muted || al.vol < 0.005) : true
        readonly property bool muted: al.node && al.node.audio ? al.node.audio.muted : false
        width: parent ? parent.width : 0
        height: 42
        opacity: al.silent ? 0.55 : 1

        Rectangle {
            id: aIcon
            scale: aIconMa.pressed ? 0.86 : 1
            Behavior on scale { NumberAnimation { duration: Motion.ms(220); easing.type: Easing.OutBack; easing.overshoot: 2.4 } }
            anchors.left: parent.left
            anchors.verticalCenter: parent.verticalCenter
            width: 34; height: 34; radius: 17
            color: Ui.liquid ? (aIconMa.containsMouse ? Ui.tileOffHover : Ui.tileOff) : (aIconMa.containsMouse ? Ui.tonalHover : Ui.tonal)
            border.width: Ui.liquid ? 1 : 0
            border.color: Ui.tileEdge
            Image {
                anchors.centerIn: parent
                width: 22; height: 22
                visible: al.iconSrc !== ""
                source: al.iconSrc
                // Chargée à la taille réellement affichée (zoom du dock compris) : sinon une image 48 px réduite sans filtre donne des escaliers.
                sourceSize: Qt.size(Math.ceil(22 * win.zoom), Math.ceil(22 * win.zoom))
                fillMode: Image.PreserveAspectFit
                smooth: true
                mipmap: true
            }
            GlyphIcon {
                forceMaterial: true
                anchors.centerIn: parent
                width: 18; height: 18
                visible: al.iconSrc === ""
                name: win.appGlyph(al.node)
                color: Theme.cream
                stroke: 1.8
            }
            MouseArea { id: aIconMa; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: if (al.node && al.node.audio) al.node.audio.muted = !al.node.audio.muted }
        }
        Item {
            id: aSlider
            anchors.left: aIcon.right
            anchors.leftMargin: 14
            anchors.right: aPct.left
            anchors.rightMargin: 8
            anchors.verticalCenter: parent.verticalCenter
            height: 36
            readonly property real shown: aMa.pressed ? aMa.dragValue : al.vol
            SliderTrack { value: aSlider.shown; off: al.silent; pressed: aMa.pressed; trackH: 16; handleH: 34 }
            MouseArea {
                id: aMa
                anchors.fill: parent
                preventStealing: true
                property real dragValue: 0
                cursorShape: Qt.PointingHandCursor
                function upd(mx) {
                    var v = Math.max(0, Math.min(1, mx / aSlider.width));
                    if (win.atEnd(v) && !win.atEnd(dragValue)) win.bump();
                    dragValue = v;
                    if (al.node && al.node.audio) { al.node.audio.muted = false; al.node.audio.volume = dragValue; }
                }
                onPressed: (m) => { dragValue = al.vol; upd(m.x); }
                onPressedChanged: win.hold(pressed)
                onPositionChanged: (m) => { if (pressed) upd(m.x); }
            }
        }
        Text {
            id: aPct
            anchors.right: parent.right
            anchors.rightMargin: 4
            anchors.verticalCenter: parent.verticalCenter
            width: 40
            horizontalAlignment: Text.AlignRight
            text: al.muted ? "Muet" : Math.round(aSlider.shown * 100) + " %"
            color: al.silent ? Theme.faint : Theme.cream
            font.family: Theme.font; font.pixelSize: 12; font.weight: Font.DemiBold
            font.features: { "tnum": 1 }
        }
        WheelHandler { onWheel: (e) => { if (al.node && al.node.audio) { var v = Math.max(0, Math.min(1, al.vol + (e.angleDelta.y > 0 ? 0.05 : -0.05))); if (win.atEnd(v)) win.bump(); al.node.audio.muted = false; al.node.audio.volume = v; } } }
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
        color: DockPins.fillRight
        border.width: 1
        border.color: Ui.liquid ? "transparent" : Ui.edge
        GlassRim {}
        HoverHandler {
            enabled: capsule.visible
            onHoveredChanged: if (hovered) { closeTimer.stop(); win.open = true; }
        }
        WheelHandler { onWheel: (e) => { var v = Math.max(0, Math.min(1, win.volume + (e.angleDelta.y > 0 ? 0.05 : -0.05))); if (win.atEnd(v)) win.bump(); win.setVolume(v); } }
        transform: Scale { origin.x: capsule.width; origin.y: capsule.height; xScale: 1 + win.stretch; yScale: 1 - win.stretch * 0.5 }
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
            width: Math.min(400, win.cardMaxW)
            height: Math.min(rows.implicitHeight + 36, win.cardMaxH)
            anchors.right: parent.right
            anchors.rightMargin: win.gap
            anchors.bottom: parent.bottom
            anchors.bottomMargin: win.open ? win.gap : -(height + 4)
            Behavior on anchors.bottomMargin { NumberAnimation { duration: win.open ? win.openMs : win.closeMs; easing.type: win.open ? Easing.OutQuart : Easing.InCubic } }
            opacity: win.open ? 1 : 0
            Behavior on opacity { NumberAnimation { duration: Motion.fast } }
            // La carte se déploie depuis le coin bas droit, avec un léger rebond (comme le coin capture).
            transformOrigin: Item.BottomRight
            scale: (win.open ? 1 : 0.55) * win.zoom
            Behavior on scale { NumberAnimation { duration: win.open ? win.openMs : win.closeMs; easing.type: win.open ? Easing.OutBack : Easing.InCubic; easing.overshoot: win.bounce } }
            // Ancrée au coin bas droit : l'étirement de butée ne dépasse jamais de l'écran.
            transform: Scale { origin.x: card.width; origin.y: card.height; xScale: 1 + win.stretch; yScale: 1 - win.stretch * 0.5 }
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
                GradientStop { position: 0; color: Ui.material ? Ui.cardGlassTop : Ui.cornerGlass(Flags.opaqueRight, false) }
                GradientStop { position: 1; color: Ui.material ? Ui.cardGlassBot : Ui.cornerGlass(Flags.opaqueRight, true) }
            }
            GlassRim { visible: Ui.liquid && win.floating && width > 8 && height > 8 }

            // Deux groupes séparés par un filet : la luminosité (portable et externe) en haut, puis le volume (général, puis le dépliant des applis) en bas, où la carte se déplie.
            Column {
                id: rows
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.top: parent.top
                anchors.margins: 18
                spacing: 12

                Column {
                    id: lumGroup
                    visible: Backlight.present || ExtBrightness.ready
                    width: parent.width
                    spacing: 4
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
                }
                Rectangle { visible: volGroup.visible && lumGroup.visible; width: parent.width; height: 1; color: Ui.material ? Ui.tonal : (Ui.liquid ? Ui.tileEdge : Ui.edge) }
                Column {
                    id: volGroup
                    visible: win.hasAudio || AudioApps.apps.length > 0
                    width: parent.width
                    spacing: 4
                    LevelRow {
                        visible: win.hasAudio
                        glyph: win.levelGlyph
                        glyphOff: "speaker-off"
                        off: win.muted || win.volume < 0.005
                        value: win.volume
                        onMoved: (v) => win.setVolume(v)
                        isMuted: win.muted
                        onIconClicked: Quickshell.execDetached([win.home + "/.config/Scripts/system/appareils/toggle_output_mute.sh"])
                    }
                    Row {
                        id: sinkRow
                        visible: win.sinks.length > 1
                        width: parent.width
                        spacing: 8
                        Repeater {
                            model: win.sinks
                            delegate: Rectangle {
                                id: st
                                scale: stMa.pressed ? 0.94 : 1
                                Behavior on scale { NumberAnimation { duration: Motion.ms(220); easing.type: Easing.OutBack; easing.overshoot: 2.4 } }
                                required property var modelData
                                readonly property bool on: win.sink === st.modelData
                                width: (sinkRow.width - (win.sinks.length - 1) * sinkRow.spacing) / win.sinks.length
                                height: 34; radius: 17
                                color: on ? Qt.alpha(Dyn.primary, 0.25) : (Ui.liquid ? (stMa.containsMouse ? Ui.tileOffHover : Ui.tileOff) : (stMa.containsMouse ? Ui.tonalHover : Ui.tonal))
                                border.width: on || Ui.liquid ? 1 : 0
                                border.color: on ? Qt.alpha(Dyn.primary, 0.6) : Ui.tileEdge
                                Behavior on color { ColorAnimation { duration: Motion.fast } }
                                Row {
                                    anchors.centerIn: parent
                                    spacing: 6
                                    GlyphIcon { forceMaterial: true; anchors.verticalCenter: parent.verticalCenter; width: 18; height: 18; name: win.sinkGlyph(st.modelData); color: st.on ? Dyn.primary : Theme.cream; stroke: 1.8 }
                                    Text {
                                        anchors.verticalCenter: parent.verticalCenter
                                        width: Math.min(implicitWidth, st.width - 54)
                                        elide: Text.ElideRight
                                        text: win.sinkLabel(st.modelData)
                                        color: st.on ? Dyn.primary : Theme.cream
                                        font.family: Theme.font; font.pixelSize: 11; font.weight: Font.DemiBold
                                    }
                                }
                                MouseArea { id: stMa; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: Pipewire.preferredDefaultAudioSink = st.modelData }
                            }
                        }
                    }
                    // Bouton déplier : les logos des applis qui jouent du son et un chevron.
                    Item {
                        id: foldWrap
                        visible: AudioApps.apps.length > 0
                        width: parent.width
                        height: 34
                    // Déplié : plus de barre vide, le bouton se réduit à une pastille ronde avec la flèche, à droite.
                    Rectangle {
                        id: foldBtn
                        scale: foldMa.pressed ? (win.appsOpen ? 0.86 : 0.97) : 1
                        Behavior on scale { NumberAnimation { duration: Motion.ms(220); easing.type: Easing.OutBack; easing.overshoot: 2.4 } }
                        anchors.right: parent.right
                        width: win.appsOpen ? 34 : parent.width
                        Behavior on width { NumberAnimation { duration: win.appsOpen ? win.openMs : win.closeMs; easing.type: win.appsOpen ? Easing.OutQuint : Easing.InOutCubic } }
                        height: 34; radius: 17
                        color: win.appsOpen ? Qt.alpha(Dyn.primary, 0.18) : (Ui.liquid ? (foldMa.containsMouse ? Ui.tileOffHover : Ui.tileOff) : (foldMa.containsMouse ? Ui.tonalHover : Ui.tonal))
                        border.width: Ui.liquid || win.appsOpen ? 1 : 0
                        border.color: win.appsOpen ? Qt.alpha(Dyn.primary, 0.5) : Ui.tileEdge
                        Behavior on color { ColorAnimation { duration: Motion.fast } }
                        Row {
                            anchors.left: parent.left
                            anchors.leftMargin: 14
                            anchors.verticalCenter: parent.verticalCenter
                            spacing: 6
                            // Les logos ne sont montrés que replié : déplié, la liste les affiche déjà.
                            opacity: win.appsOpen ? 0 : 1
                            visible: opacity > 0.01
                            Behavior on opacity { NumberAnimation { duration: Motion.fast } }
                            Repeater {
                                model: Math.min(4, AudioApps.apps.length)
                                delegate: Item {
                                    id: fi
                                    required property int index
                                    readonly property var nd: AudioApps.apps[fi.index]
                                    readonly property string src: fi.nd ? AudioApps.icon(fi.nd) : ""
                                                                        width: 20; height: 20
                                    opacity: fi.nd && fi.nd.audio && (fi.nd.audio.muted || fi.nd.audio.volume < 0.005) ? 0.45 : 1
                                    Image {
                                        anchors.fill: parent
                                        visible: fi.src !== ""
                                        source: fi.src
                                        sourceSize: Qt.size(Math.ceil(20 * win.zoom), Math.ceil(20 * win.zoom))
                                        fillMode: Image.PreserveAspectFit
                                        smooth: true
                                        mipmap: true
                                    }
                                    GlyphIcon { forceMaterial: true; anchors.centerIn: parent; width: 16; height: 16; visible: fi.src === ""; name: win.appGlyph(fi.nd); color: Theme.cream; stroke: 1.8 }
                                }
                            }
                        }
                        GlyphIcon {
                            forceMaterial: true
                            anchors.right: parent.right
                            anchors.rightMargin: win.appsOpen ? 7 : 12
                            Behavior on anchors.rightMargin { NumberAnimation { duration: win.appsOpen ? win.openMs : win.closeMs; easing.type: Easing.OutCubic } }
                            anchors.verticalCenter: parent.verticalCenter
                            width: 20; height: 20
                            name: "chevron-down"
                            color: win.appsOpen ? Dyn.primary : Theme.cream
                            stroke: 1.8
                            rotation: win.appsOpen ? 180 : 0
                            Behavior on rotation { NumberAnimation { duration: win.appsOpen ? win.openMs : win.closeMs; easing.type: Easing.OutBack; easing.overshoot: win.bounce } }
                        }
                        MouseArea { id: foldMa; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: win.appsOpen = !win.appsOpen }
                    }
                    }
                    // Liste dépliée : défile si elle dépasse la place disponible sur l'écran.
                    Flickable {
                        id: appsFlick
                        visible: foldWrap.visible && height > 0.5
                        width: parent.width
                        clip: true
                        contentWidth: width
                        contentHeight: appsCol.implicitHeight
                        boundsBehavior: Flickable.StopAtBounds
                        interactive: contentHeight > height + 0.5
                        // Place restante = hauteur max de la carte moins le reste (marges, volume, sorties, bouton, filet, luminosité).
                        readonly property real room: win.cardMaxH - 36 - 4
                            - (win.hasAudio ? 46 : 0) - (sinkRow.visible ? 38 : 0) - 38
                            - (lumGroup.visible ? lumGroup.implicitHeight + 25 : 0)
                        height: win.appsOpen && AudioApps.apps.length > 0 ? Math.min(contentHeight, Math.max(84, room)) : 0
                        Behavior on height { NumberAnimation { duration: win.appsOpen ? win.openMs : win.closeMs; easing.type: win.appsOpen ? Easing.OutBack : Easing.InOutCubic; easing.overshoot: win.bounce } }
                        Column {
                            id: appsCol
                            width: appsFlick.width
                            spacing: 4
                            // Le contenu se révèle en glissant et en apparaissant, un peu après le début de l'ouverture.
                            opacity: win.appsOpen ? 1 : 0
                            Behavior on opacity { NumberAnimation { duration: Motion.ms(win.appsOpen ? 260 : 120); easing.type: Easing.OutCubic } }
                            transform: Translate {
                                y: win.appsOpen ? 0 : -10
                                Behavior on y { NumberAnimation { duration: win.appsOpen ? win.openMs : win.closeMs; easing.type: Easing.OutBack; easing.overshoot: win.bounce } }
                            }
                            Repeater {
                                model: win.open ? AudioApps.apps : []
                                delegate: AppLevel { required property var modelData; node: modelData }
                            }
                        }
                    }
                }
            }
        }
    }
}
