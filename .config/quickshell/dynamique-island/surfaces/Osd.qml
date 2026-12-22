import QtQuick
import Quickshell
import Quickshell.Widgets
import Quickshell.Hyprland
import Quickshell.Services.Pipewire
import "../Singletons"
import "../components"

Item {
    id: root

    property real s: 1
    property string screenName: ""
    property bool suppressed: false
    property bool expanded: false
    property bool flashing: false
    property string kind: "volume"
    property bool armed: false
    property int holdExtends: 0

    /**
     * The player the current flash speaks for. Normally the active source, but an
     * announce can point it at another player that just started, so a video over
     * your music still gets its own flash without stealing the surface.
     */
    property var pendingSubject: null
    readonly property var subject: pendingSubject ? pendingSubject : Players.active
    readonly property bool subjectHas: subject !== null
    readonly property bool subjectPlaying: subjectHas && subject.isPlaying
    readonly property string subjectTitle: subjectHas ? Players.refineTitle(subject, subject.trackTitle || Players.labelOf(subject)) : ""
    readonly property string subjectArtist: subjectHas ? Theme.joinArtists(subject.trackArtists, subject.trackArtist) : ""
    readonly property string subjectIcon: subjectHas ? Players.appIconFor(subject) : ""

    /** Subject art, live so a cover that lands a beat after the title still resolves; the key forces a reload when a browser reuses one file path. */
    readonly property string liveArt: {
        if (!subjectHas)
            return "";
        var u = Players.artUrlFor(subject);
        if (!u)
            return "";
        return u.indexOf("file:") === 0 ? u + "#" + Players.keyFor(subject) : u;
    }

    readonly property real brightness: Backlight.brightness
    readonly property int kbdLevel: KbdBacklight.level
    readonly property int kbdMax: KbdBacklight.max
    readonly property bool capsOn: LockKeys.caps
    readonly property bool numOn: LockKeys.num
    readonly property bool fnOn: LockKeys.fn
    property bool recordStarted: false

    readonly property var sink: Pipewire.defaultAudioSink
    /** Muet = vraiment coupé OU volume à 0 : toggle_output_mute.sh « coupe »
     *  en mettant le volume à 0 % (sans activer le flag mute), donc la seule
     *  vraie mute ne suffisait pas à afficher l'icône haut-parleur barré. */
    readonly property bool muted: sink && sink.audio ? (sink.audio.muted || sink.audio.volume < 0.005) : false
    readonly property real volume: sink && sink.audio ? Math.max(0, Math.min(1, sink.audio.volume)) : 0

    readonly property var source: Pipewire.defaultAudioSource
    readonly property bool micMuted: source && source.audio ? source.audio.muted : false
    readonly property real micVolume: source && source.audio ? Math.max(0, Math.min(1, source.audio.volume)) : 0

    /** Applis qui jouent du son, listées sous le volume général (4 au plus). */
    readonly property var volApps: AudioApps.apps.slice(0, 4)
    /** Barres épaisses à poignée : Material (poignée verticale) et verre liquide (bouton rond). */
    readonly property bool thick: Ui.material || Ui.liquid
    readonly property bool knob: Ui.liquid
    /** Couleur des remplissages de barres : celle des tuiles actives en Material. */
    readonly property color barFill: Ui.sliderFill
    readonly property bool volWithApps: kind === "volume" && volApps.length > 0

    /** Bureaux : juste de quoi contenir les points ; la capsule prend la taille EXACTE de la pilule de repos (OsdPopup.coverW/H),
     *  donc plus de saut de taille entre l'île et l'animation de changement de bureau. */
    readonly property real desiredW: kind === "workspace" ? wsIndicator.implicitWidth + 28 * s
        : (kind === "msg" ? Math.max(190 * s, msgRow.contentW + 36 * s)
        : (kind === "track" ? 344 * s : (kind === "record" ? 256 * s : (volWithApps ? 280 * s : 248 * s))))
    /** Replié (Flags.appVolOpen faux) : une seule rangée de puces icône + %. */
    readonly property real desiredH: kind === "workspace" ? 30 * s
        : kind === "track" ? 64 * s
        : !volWithApps ? 44 * s
        : Flags.appVolOpen ? 44 * s + 10 * s + volApps.length * 16 * s + (volApps.length - 1) * 6 * s
        : 44 * s + 10 * s + 18 * s

    /**
     * Active workspace name on this monitor. Any switch (Super+arrow,
     * Super+wheel, clicking a dot) changes it, so flashing the workspace OSD
     * here briefly morphs the pill open to show where you landed. The arm timer
     * swallows the initial populate, so login doesn't flash. Skipped while the
     * pill is expanded: the hover/surface pill already shows the live dots with
     * the active one marked, so the OSD would only be a redundant morph.
     */
    readonly property string activeWsName: {
        var mons = Hyprland.monitors.values;
        for (var i = 0; i < mons.length; i++)
            if (mons[i].name === screenName)
                return mons[i].activeWorkspace ? mons[i].activeWorkspace.name : "";
        return "";
    }
    onActiveWsNameChanged: if (activeWsName.length > 0 && !expanded && !(Number(activeWsName) >= 900) && activeWsName.indexOf("vide-") !== 0) flash("workspace");

    /**
     * Media (track) flashes are intentionally disabled: a playing browser throws
     * an announce on every title/metadata churn, so any autoplaying feed
     * (YouTube Shorts, Instagram Reels) would pop the pill open on loop. The
     * media surface is the one now-playing view; no OSD flash for it.
     */

    /**
     * Every pill carries its own Osd but the volume/track/battery signals are
     * global, so without this gate one keypress flashes every monitor at once.
     * Workspace flashes skip it: those are already keyed to this screen's own
     * active workspace.
     */
    readonly property bool onFocusedMonitor: !FocusMon.name || FocusMon.name === screenName

    /** Souris sur la capsule (OsdPopup) : elle reste affichée. */
    property bool hold: false
    onHoldChanged: if (!hold && flashing) hideTimer.restart()

    readonly property real maxVol: Math.max(1, Flags.soundMaxVolume / 100)
    function setVolume(v) {
        if (!sink || !sink.audio) return;
        sink.audio.muted = false;
        sink.audio.volume = Math.max(0, Math.min(maxVol, v));
    }
    function toggleMute() {
        Quickshell.execDetached([Quickshell.env("HOME") + "/.config/Scripts/system/appareils/toggle_output_mute.sh"]);
    }
    /** Molette sur la capsule : ±5 % sur ce qu'elle montre. */
    /** Butée : volume ou luminosité arrivé à 0 ou au maximum (OsdPopup étire un peu la capsule). */
    signal bumped()
    function checkVolumeLimit() {
        if (sink && sink.audio && (sink.audio.volume >= maxVol - 0.005 || sink.audio.volume <= 0.005)) bumped();
    }
    function nudge(d) {
        if (kind === "volume" && ((d > 0 && volume >= maxVol - 0.005) || (d < 0 && volume <= 0.005))) bumped();
        if (kind === "volume") setVolume(volume + d * 0.05);
        else if (kind === "mic" && source && source.audio) source.audio.volume = Math.max(0, Math.min(1, micVolume + d * 0.05));
        else if (kind === "brightness") Devices.setBacklight(brightness * 100 + d * 5);
    }

    function flash(which) {
        if (!armed || suppressed)
            return false;
        // Message libre (mpv…) : écran demandé s'il y en a un, sinon celui qui a le focus.
        if (which === "msg" && OsdMsg.target.length > 0) {
            if (OsdMsg.target !== screenName)
                return false;
        } else if (which !== "workspace" && !onFocusedMonitor)
            return false;
        if (which === "track" && flashing && (kind === "volume" || kind === "brightness"))
            return false;
        if (which === "track")
            holdExtends = 0;
        kind = which;
        flashing = true;
        hideTimer.interval = (which === "battery" || which === "record" || which === "msg") ? 2000 : 1800;
        hideTimer.restart();
        return true;
    }

    onSuppressedChanged: {
        if (suppressed) {
            hideTimer.stop();
            flashing = false;
        }
    }

    Timer {
        interval: 1500
        running: true
        onTriggered: root.armed = true
    }

    Timer {
        id: hideTimer
        interval: 1800
        onTriggered: {
            if (root.hold) {
                hideTimer.interval = 600;
                hideTimer.restart();
            } else if (root.kind === "track" && cover.status !== Image.Ready && root.liveArt.length > 0 && root.holdExtends < 5) {
                root.holdExtends++;
                hideTimer.interval = 350;
                hideTimer.restart();
            } else {
                root.flashing = false;
            }
        }
    }

    PwObjectTracker {
        objects: [root.sink, root.source].filter(Boolean)
    }

    Connections {
        target: root.sink && root.sink.audio ? root.sink.audio : null
        function onVolumesChanged() { if (root.flash("volume")) root.checkVolumeLimit(); }
        function onMutedChanged() { root.flash("volume"); }
    }

    Connections {
        target: root.source && root.source.audio ? root.source.audio : null
        function onMutedChanged() { root.flash("mic"); }
    }

    Connections {
        target: Players
        function onAnnounce(player) {
            root.pendingSubject = player;
        }
    }

    Connections {
        target: Battery
        enabled: Battery.present
        function onChargingChanged() {
            if (Battery.charging)
                root.flash("battery");
        }
    }

    Connections {
        target: ScreenRec
        function onRecordingChanged() {
            root.recordStarted = ScreenRec.recording;
            root.flash("record");
        }
    }

    Connections {
        target: Backlight
        function onChanged() {
            if (root.flash("brightness") && (root.brightness >= 0.995 || root.brightness <= 0.015))
                root.bumped();
        }
    }

    Connections {
        target: KbdBacklight
        function onChanged() {
            root.flash("kbd");
        }
    }

    Connections {
        target: LockKeys
        function onPulse(kind) { root.flash(kind); }
    }

    Connections {
        target: OsdMsg
        function onPulse() { root.flash("msg"); }
    }

    /** Poignée Material d'une barre (piste en pilule, remplissage d'accent, poignée qui dépasse) : posée au bout du remplissage. */
    component BarHandle: Rectangle {
        property real frac: 0
        property color tint: Theme.vermLit
        visible: root.thick
        width: root.knob ? parent.height + 6 * root.s : 4 * root.s
        height: root.knob ? width : parent.height + 10 * root.s
        radius: width / 2
        anchors.verticalCenter: parent.verticalCenter
        x: Math.max(0, Math.min(parent.width - width, parent.width * frac - width / 2))
        // Verre liquide : bouton rond clair à liseré d'accent ; Material : poignée de la couleur de la barre.
        color: root.knob ? Theme.bright : tint
        border.width: root.knob ? 2 * root.s : 0
        border.color: Qt.alpha(tint, 0.6)
        Behavior on x { NumberAnimation { duration: Motion.fast } }
    }

    /** État on/off des touches verrou : pastille d'accent quand activé (Material), texte simple sinon. */
    component LockState: Item {
        property bool on: false
        anchors.right: parent.right
        anchors.verticalCenter: parent.verticalCenter
        width: chip.implicitWidth
        height: chip.implicitHeight
        Rectangle {
            id: chip
            readonly property real implicitWidth: lbl.implicitWidth + (root.thick ? 20 * root.s : 0)
            readonly property real implicitHeight: root.thick ? 22 * root.s : lbl.implicitHeight
            anchors.fill: parent
            radius: height / 2
            color: !root.thick ? "transparent" : (parent.on ? Ui.tileOn : Ui.tileOff)
            border.width: Ui.liquid ? 1 : 0
            border.color: parent.on ? Ui.tileOnEdge : Ui.tileEdge
            Behavior on color { ColorAnimation { duration: Motion.fast } }
            Text {
                id: lbl
                anchors.centerIn: parent
                text: parent.parent.on ? "Activé" : "Désactivé"
                color: parent.parent.on ? (root.thick ? Ui.activeText : Theme.cream) : Theme.dim
                font.family: Theme.font
                font.pixelSize: 11 * root.s
                font.weight: Font.DemiBold
            }
        }
    }

    Item {
        id: volRow
        anchors.fill: parent
        opacity: root.kind === "volume" ? 1 : 0
        visible: opacity > 0.01
        Behavior on opacity { NumberAnimation { duration: Motion.fast } }

        Item {
            id: volMain
            anchors.top: parent.top
            width: parent.width
            height: (root.thick ? 24 : 20) * root.s

            GlyphIcon {
                id: volGlyph
                anchors.left: parent.left
                anchors.verticalCenter: parent.verticalCenter
                width: 17 * root.s
                height: 17 * root.s
                name: root.muted ? "speaker-off" : Casque.onHeadphones ? "headphones" : (root.volume < 0.34 ? "speaker-low" : "speaker")
                color: root.muted ? Theme.vermLit : Theme.iconDim
                stroke: 1.7
                MouseArea {
                    anchors.fill: parent
                    anchors.margins: -4 * root.s
                    cursorShape: Qt.PointingHandCursor
                    onClicked: root.toggleMute()
                }
            }

            Text {
                id: volPct
                anchors.right: parent.right
                anchors.verticalCenter: parent.verticalCenter
                width: 32 * root.s
                horizontalAlignment: Text.AlignRight
                text: Math.round(root.volume * 100) + "%"
                color: root.muted ? Theme.dim : Theme.cream
                font.family: Theme.font
                font.pixelSize: 11 * root.s
                font.weight: Font.DemiBold
                font.features: { "tnum": 1 }
            }

            Rectangle {
                id: volBar
                anchors.left: volGlyph.right
                anchors.leftMargin: 12 * root.s
                anchors.right: volPct.left
                anchors.rightMargin: 12 * root.s
                anchors.verticalCenter: parent.verticalCenter
                height: root.thick ? 12 * root.s : (volDrag.containsMouse || volDrag.pressed ? 6 * root.s : 4 * root.s)
                radius: height / 2
                color: root.thick ? Ui.trackColor : Theme.threadBg
                Behavior on height { NumberAnimation { duration: Motion.fast } }

                MouseArea {
                    id: volDrag
                    anchors.fill: parent
                    anchors.topMargin: -8 * root.s
                    anchors.bottomMargin: -8 * root.s
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onPressed: (mouse) => root.setVolume(mouse.x / volBar.width)
                    onPositionChanged: (mouse) => { if (pressed) root.setVolume(mouse.x / volBar.width); }
                }

                Rectangle {
                    anchors.left: parent.left
                    anchors.top: parent.top
                    anchors.bottom: parent.bottom
                    width: root.thick ? Math.max(0, parent.width * root.volume - (root.knob ? 8 : 6) * root.s) : parent.width * root.volume
                    radius: parent.radius
                    color: root.muted ? Theme.vermDim : Casque.onHeadphones && root.volume > Casque.limit / 100 + 0.004 ? Theme.stateBad : root.barFill
                    Behavior on width { NumberAnimation { duration: Motion.fast } }
                    Behavior on color { ColorAnimation { duration: Motion.fast } }
                }
                BarHandle { frac: root.volume; tint: root.muted ? Theme.vermDim : Casque.onHeadphones && root.volume > Casque.limit / 100 + 0.004 ? Theme.stateBad : root.barFill }
            }
        }

        // Replié : puces icône + pourcentage, centrées sous la barre.
        Row {
            anchors.top: volMain.bottom
            anchors.topMargin: 10 * root.s
            anchors.horizontalCenter: parent.horizontalCenter
            spacing: 6 * root.s
            opacity: root.volWithApps && !Flags.appVolOpen ? 1 : 0
            visible: opacity > 0.01
            Behavior on opacity { NumberAnimation { duration: Motion.fast } }
            Repeater {
                model: root.volWithApps && !Flags.appVolOpen ? root.volApps : []
                delegate: Rectangle {
                    id: chip
                    required property var modelData
                    readonly property var au: chip.modelData ? chip.modelData.audio : null
                    readonly property bool cMuted: !!(chip.au && (chip.au.muted || chip.au.volume < 0.005))
                    readonly property string iconSrc: AudioApps.icon(chip.modelData)
                    height: 18 * root.s
                    width: chipRow.implicitWidth + 14 * root.s
                    radius: height / 2
                    color: Theme.frameBg
                    border.width: 1
                    border.color: Theme.frameBorder
                    Row {
                        id: chipRow
                        anchors.centerIn: parent
                        spacing: 5 * root.s
                        Item {
                            anchors.verticalCenter: parent.verticalCenter
                            width: 12 * root.s
                            height: 12 * root.s
                            opacity: chip.cMuted ? 0.4 : 1
                            Image {
                                anchors.fill: parent
                                visible: chip.iconSrc !== ""
                                source: chip.iconSrc
                                sourceSize: Qt.size(24, 24)
                                asynchronous: true
                            }
                            GlyphIcon {
                                anchors.fill: parent
                                visible: chip.iconSrc === ""
                                name: "music"
                                color: Theme.iconDim
                            }
                        }
                        Text {
                            anchors.verticalCenter: parent.verticalCenter
                            text: chip.au && chip.au.muted ? "off" : Math.round(Math.max(0, Math.min(1, chip.au ? chip.au.volume : 0)) * 100) + "%"
                            color: chip.cMuted ? Theme.dim : Theme.subtle
                            font.family: Theme.font
                            font.pixelSize: 10 * root.s
                            font.weight: Font.DemiBold
                            font.features: { "tnum": 1 }
                        }
                    }
                }
            }
        }

        Column {
            anchors.top: volMain.bottom
            anchors.topMargin: 10 * root.s
            width: parent.width
            spacing: 6 * root.s
            opacity: root.volWithApps && Flags.appVolOpen ? 1 : 0
            visible: opacity > 0.01
            Behavior on opacity { NumberAnimation { duration: Motion.fast } }
            Repeater {
                model: root.volWithApps && Flags.appVolOpen ? root.volApps : []
                delegate: Item {
                    id: va
                    required property var modelData
                    readonly property var au: va.modelData ? va.modelData.audio : null
                    readonly property bool vMuted: !!(va.au && (va.au.muted || va.au.volume < 0.005))
                    readonly property real vVol: va.au ? Math.max(0, Math.min(1, va.au.volume)) : 0
                    readonly property string iconSrc: AudioApps.icon(va.modelData)
                    width: parent.width
                    height: 16 * root.s

                    Item {
                        id: vaIcon
                        anchors.left: parent.left
                        anchors.verticalCenter: parent.verticalCenter
                        width: 15 * root.s
                        height: 15 * root.s
                        opacity: va.vMuted ? 0.4 : 1
                        Image {
                            anchors.fill: parent
                            visible: va.iconSrc !== ""
                            source: va.iconSrc
                            sourceSize: Qt.size(32, 32)
                            asynchronous: true
                        }
                        GlyphIcon {
                            anchors.fill: parent
                            visible: va.iconSrc === ""
                            name: "music"
                            color: Theme.iconDim
                        }
                    }
                    Text {
                        id: vaName
                        anchors.left: vaIcon.right
                        anchors.leftMargin: 8 * root.s
                        anchors.verticalCenter: parent.verticalCenter
                        width: 62 * root.s
                        elide: Text.ElideRight
                        text: AudioApps.name(va.modelData)
                        color: va.vMuted ? Theme.dim : Theme.subtle
                        font.family: Theme.font
                        font.pixelSize: 10 * root.s
                    }
                    Text {
                        id: vaPct
                        anchors.right: parent.right
                        anchors.verticalCenter: parent.verticalCenter
                        width: 32 * root.s
                        horizontalAlignment: Text.AlignRight
                        text: va.au && va.au.muted ? "off" : Math.round(va.vVol * 100) + "%"
                        color: va.vMuted ? Theme.dim : Theme.subtle
                        font.family: Theme.font
                        font.pixelSize: 10 * root.s
                        font.features: { "tnum": 1 }
                    }
                    Rectangle {
                        id: vaBar
                        anchors.left: vaName.right
                        anchors.leftMargin: 8 * root.s
                        anchors.right: vaPct.left
                        anchors.rightMargin: 12 * root.s
                        anchors.verticalCenter: parent.verticalCenter
                        height: root.thick ? 8 * root.s : (vaDrag.containsMouse || vaDrag.pressed ? 5 * root.s : 3 * root.s)
                        radius: height / 2
                        color: root.thick ? Ui.trackColor : Theme.threadBg
                        Behavior on height { NumberAnimation { duration: Motion.fast } }
                        function set(x) {
                            if (!va.au) return;
                            va.au.muted = false;
                            va.au.volume = Math.max(0, Math.min(1, x / vaBar.width));
                        }
                        MouseArea {
                            id: vaDrag
                            anchors.fill: parent
                            anchors.topMargin: -6 * root.s
                            anchors.bottomMargin: -6 * root.s
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onPressed: (mouse) => vaBar.set(mouse.x)
                            onPositionChanged: (mouse) => { if (pressed) vaBar.set(mouse.x); }
                        }
                        Rectangle {
                            anchors.left: parent.left
                            anchors.top: parent.top
                            anchors.bottom: parent.bottom
                            width: parent.width * va.vVol
                            radius: parent.radius
                            color: va.vMuted ? Theme.vermDim : root.barFill
                            opacity: root.thick ? 1 : 0.85
                            Behavior on width { NumberAnimation { duration: Motion.fast } }
                        }
                    }
                }
            }
        }
    }

    Item {
        id: micRow
        anchors.fill: parent
        opacity: root.kind === "mic" ? 1 : 0
        visible: opacity > 0.01
        Behavior on opacity { NumberAnimation { duration: Motion.fast } }

        GlyphIcon {
            id: micGlyph
            anchors.left: parent.left
            anchors.verticalCenter: parent.verticalCenter
            width: 17 * root.s
            height: 17 * root.s
            name: root.micMuted ? "mic-off" : "mic"
            color: root.micMuted ? Theme.dim : Theme.iconDim
            stroke: 1.7
        }

        Text {
            id: micPct
            anchors.right: parent.right
            anchors.verticalCenter: parent.verticalCenter
            width: 32 * root.s
            horizontalAlignment: Text.AlignRight
            text: root.micMuted ? "off" : Math.round(root.micVolume * 100) + "%"
            color: root.micMuted ? Theme.dim : Theme.cream
            font.family: Theme.font
            font.pixelSize: 11 * root.s
            font.weight: Font.DemiBold
            font.features: { "tnum": 1 }
        }

        Rectangle {
            anchors.left: micGlyph.right
            anchors.leftMargin: 12 * root.s
            anchors.right: micPct.left
            anchors.rightMargin: 12 * root.s
            anchors.verticalCenter: parent.verticalCenter
            height: root.thick ? 12 * root.s : 4 * root.s
            radius: height / 2
            color: root.thick ? Ui.trackColor : Theme.threadBg

            Rectangle {
                anchors.left: parent.left
                anchors.top: parent.top
                anchors.bottom: parent.bottom
                width: root.thick ? Math.max(0, parent.width * root.micVolume - 6 * root.s) : parent.width * root.micVolume
                radius: parent.radius
                color: root.micMuted ? Theme.vermDim : root.barFill
                Behavior on width { NumberAnimation { duration: Motion.fast } }
                Behavior on color { ColorAnimation { duration: Motion.fast } }
            }
            BarHandle { frac: root.micVolume; tint: root.micMuted ? Theme.vermDim : root.barFill }
        }
    }

    Item {
        id: trackRow
        anchors.fill: parent
        opacity: root.kind === "track" ? 1 : 0
        visible: opacity > 0.01
        Behavior on opacity { NumberAnimation { duration: Motion.fast } }

        ClippingRectangle {
            id: coverBox
            anchors.left: parent.left
            anchors.verticalCenter: parent.verticalCenter
            width: 44 * root.s
            height: 44 * root.s
            radius: 8 * root.s
            color: Theme.tileBg

            Image {
                id: cover
                anchors.fill: parent
                source: root.kind === "track" ? root.liveArt : ""
                sourceSize: Qt.size(Math.ceil(width * 2), Math.ceil(height * 2))
                fillMode: Image.PreserveAspectCrop
                asynchronous: true
                cache: String(source).indexOf("file:") !== 0
                opacity: status === Image.Ready ? 1 : 0
                /** Art that arrives late still earns a moment on screen, so a cover
                 *  decoded near the end of the flash is actually seen. */
                onStatusChanged: if (status === Image.Ready && root.flashing && root.kind === "track") {
                    hideTimer.interval = 1300;
                    hideTimer.restart();
                }
            }
            GlyphIcon {
                anchors.centerIn: parent
                width: parent.width * 0.42
                height: width
                name: "music"
                color: Theme.subtle
                visible: cover.status !== Image.Ready
            }

            /** The source's own app icon, sat as a small badge on the art corner. */
            Rectangle {
                anchors.right: parent.right
                anchors.bottom: parent.bottom
                anchors.margins: 3 * root.s
                width: 18 * root.s
                height: 18 * root.s
                radius: width / 2
                color: Ui.fillBot
                visible: srcIcon.status === Image.Ready

                Image {
                    id: srcIcon
                    anchors.centerIn: parent
                    width: 12 * root.s
                    height: 12 * root.s
                    sourceSize: Qt.size(Math.ceil(width * 2), Math.ceil(height * 2))
                    fillMode: Image.PreserveAspectFit
                    asynchronous: true
                    smooth: true
                    source: root.kind === "track" ? root.subjectIcon : ""
                }
            }
        }

        GlyphIcon {
            id: trackCtrl
            anchors.right: parent.right
            anchors.verticalCenter: parent.verticalCenter
            width: 18 * root.s
            height: 18 * root.s
            name: root.subjectPlaying ? "play" : "pause"
            color: root.subjectPlaying ? Theme.vermLit : Theme.iconDim
        }

        Column {
            anchors.left: coverBox.right
            anchors.leftMargin: 12 * root.s
            anchors.right: trackCtrl.left
            anchors.rightMargin: 12 * root.s
            anchors.verticalCenter: parent.verticalCenter
            spacing: 3 * root.s

            Text {
                width: parent.width
                text: root.subjectHas ? root.subjectTitle : "Rien en lecture"
                color: Theme.cream
                font.family: Theme.font
                font.pixelSize: 14 * root.s
                font.weight: Font.DemiBold
                maximumLineCount: 1
                elide: Text.ElideRight
            }

            Text {
                width: parent.width
                text: root.subjectArtist
                color: Theme.dim
                font.family: Theme.font
                font.pixelSize: 11 * root.s
                maximumLineCount: 1
                elide: Text.ElideRight
                visible: text.length > 0
            }
        }
    }

    Item {
        id: brightRow
        anchors.fill: parent
        opacity: root.kind === "brightness" ? 1 : 0
        visible: opacity > 0.01
        Behavior on opacity { NumberAnimation { duration: Motion.fast } }

        GlyphIcon {
            id: brightGlyph
            anchors.left: parent.left
            anchors.verticalCenter: parent.verticalCenter
            width: 17 * root.s
            height: 17 * root.s
            name: "sun"
            color: Theme.iconDim
            stroke: 1.7
        }

        Text {
            id: brightPct
            anchors.right: parent.right
            anchors.verticalCenter: parent.verticalCenter
            width: 32 * root.s
            horizontalAlignment: Text.AlignRight
            text: Math.round(root.brightness * 100) + "%"
            color: Theme.cream
            font.family: Theme.font
            font.pixelSize: 11 * root.s
            font.weight: Font.DemiBold
            font.features: { "tnum": 1 }
        }

        Rectangle {
            id: brightBar
            anchors.left: brightGlyph.right
            anchors.leftMargin: 12 * root.s
            anchors.right: brightPct.left
            anchors.rightMargin: 12 * root.s
            anchors.verticalCenter: parent.verticalCenter
            height: root.thick ? 12 * root.s : (brightDrag.containsMouse || brightDrag.pressed ? 6 * root.s : 4 * root.s)
            radius: height / 2
            color: root.thick ? Ui.trackColor : Theme.threadBg
            Behavior on height { NumberAnimation { duration: Motion.fast } }

            MouseArea {
                id: brightDrag
                anchors.fill: parent
                anchors.topMargin: -8 * root.s
                anchors.bottomMargin: -8 * root.s
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onPressed: (mouse) => Devices.setBacklight(mouse.x / brightBar.width * 100)
                onPositionChanged: (mouse) => { if (pressed) Devices.setBacklight(mouse.x / brightBar.width * 100); }
            }

            Rectangle {
                anchors.left: parent.left
                anchors.top: parent.top
                anchors.bottom: parent.bottom
                width: root.thick ? Math.max(0, parent.width * root.brightness - 6 * root.s) : parent.width * root.brightness
                radius: parent.radius
                color: root.barFill
                Behavior on width { NumberAnimation { duration: Motion.fast } }
            }
            BarHandle { frac: root.brightness; tint: root.barFill }
        }
    }

    Item {
        id: kbdRow
        anchors.fill: parent
        opacity: root.kind === "kbd" ? 1 : 0
        visible: opacity > 0.01
        Behavior on opacity { NumberAnimation { duration: Motion.fast } }

        GlyphIcon {
            id: kbdGlyph
            anchors.left: parent.left
            anchors.verticalCenter: parent.verticalCenter
            width: 17 * root.s
            height: 17 * root.s
            name: "keyboard"
            color: root.kbdLevel === 0 ? Theme.dim : Theme.iconDim
            stroke: 1.7
        }

        // Pas de texte : un soleil qui grossit et s'éclaire avec le niveau
        // (éteint = petit soleil grisé) ; les segments donnent le détail.
        Item {
            id: kbdLabel
            anchors.right: parent.right
            anchors.verticalCenter: parent.verticalCenter
            width: 17 * root.s
            height: 17 * root.s
            readonly property real frac: root.kbdMax > 0 ? root.kbdLevel / root.kbdMax : 0

            GlyphIcon {
                anchors.centerIn: parent
                width: parent.width
                height: parent.height
                name: "sun"
                stroke: 1.7
                color: root.kbdLevel === 0 ? Theme.dim : Theme.vermLit
                opacity: root.kbdLevel === 0 ? 0.55 : 0.55 + 0.45 * kbdLabel.frac
                scale: 0.7 + 0.3 * kbdLabel.frac
                Behavior on scale { NumberAnimation { duration: Motion.fast; easing.type: Easing.OutBack } }
                Behavior on opacity { NumberAnimation { duration: Motion.fast } }
                Behavior on color { ColorAnimation { duration: Motion.fast } }
            }
        }

        Row {
            anchors.left: kbdGlyph.right
            anchors.leftMargin: 12 * root.s
            anchors.right: kbdLabel.left
            anchors.rightMargin: 12 * root.s
            anchors.verticalCenter: parent.verticalCenter
            height: (root.thick ? 12 : 4) * root.s
            spacing: (root.thick ? 6 : 4) * root.s

            Repeater {
                model: root.kbdMax
                delegate: Rectangle {
                    id: kbdSeg
                    required property int index
                    readonly property Item segRow: kbdSeg.parent
                    width: segRow ? (segRow.width - (root.kbdMax - 1) * segRow.spacing) / root.kbdMax : 20 * root.s
                    height: parent.height
                    radius: height / 2
                    color: index < root.kbdLevel ? root.barFill : (root.thick ? Ui.trackColor : Theme.threadBg)
                    Behavior on color { ColorAnimation { duration: Motion.fast } }
                }
            }
        }
    }

    /** Verr Maj / Verr Num : simple etat on/off (voir LockKeys.qml), pas de
     *  jauge a plusieurs niveaux comme kbd/volume — icone + libelle a gauche,
     *  etat a droite, meme structure que la rangee mic sans la barre. */
    Item {
        id: capsRow
        anchors.fill: parent
        opacity: root.kind === "capslock" ? 1 : 0
        visible: opacity > 0.01
        Behavior on opacity { NumberAnimation { duration: Motion.fast } }

        GlyphIcon {
            id: capsGlyph
            anchors.left: parent.left
            anchors.verticalCenter: parent.verticalCenter
            width: 17 * root.s
            height: 17 * root.s
            name: "type"
            color: root.capsOn ? Theme.vermLit : Theme.dim
            stroke: 1.7
        }

        Text {
            anchors.left: capsGlyph.right
            anchors.leftMargin: 12 * root.s
            anchors.verticalCenter: parent.verticalCenter
            text: "Verr Maj"
            color: Theme.subtle
            font.family: Theme.font
            font.pixelSize: 11.5 * root.s
            font.weight: Font.DemiBold
        }

        LockState { on: root.capsOn }
    }

    Item {
        id: numRow
        anchors.fill: parent
        opacity: root.kind === "numlock" ? 1 : 0
        visible: opacity > 0.01
        Behavior on opacity { NumberAnimation { duration: Motion.fast } }

        GlyphIcon {
            id: numGlyph
            anchors.left: parent.left
            anchors.verticalCenter: parent.verticalCenter
            width: 17 * root.s
            height: 17 * root.s
            name: "keyboard"
            color: root.numOn ? Theme.vermLit : Theme.dim
            stroke: 1.7
        }

        Text {
            anchors.left: numGlyph.right
            anchors.leftMargin: 12 * root.s
            anchors.verticalCenter: parent.verticalCenter
            text: "Verr Num"
            color: Theme.subtle
            font.family: Theme.font
            font.pixelSize: 11.5 * root.s
            font.weight: Font.DemiBold
        }

        LockState { on: root.numOn }
    }

    Item {
        id: fnRow
        anchors.fill: parent
        opacity: root.kind === "fnlock" ? 1 : 0
        visible: opacity > 0.01
        Behavior on opacity { NumberAnimation { duration: Motion.fast } }

        GlyphIcon {
            id: fnGlyph
            anchors.left: parent.left
            anchors.verticalCenter: parent.verticalCenter
            width: 17 * root.s
            height: 17 * root.s
            name: root.fnOn ? "lock" : "keyboard"
            color: root.fnOn ? Theme.vermLit : Theme.dim
            stroke: 1.7
        }

        Text {
            anchors.left: fnGlyph.right
            anchors.leftMargin: 12 * root.s
            anchors.verticalCenter: parent.verticalCenter
            text: "Fn Lock"
            color: Theme.subtle
            font.family: Theme.font
            font.pixelSize: 11.5 * root.s
            font.weight: Font.DemiBold
        }

        LockState { on: root.fnOn }
    }

    /** Message libre (OsdMsg, envoyé par IPC, ex. mode nuit de mpv) : icône + texte, la capsule s'élargit au texte. */
    Item {
        id: msgRow
        anchors.fill: parent
        readonly property real contentW: msgGlyph.width + 12 * root.s + msgLabel.implicitWidth
        opacity: root.kind === "msg" ? 1 : 0
        visible: opacity > 0.01
        Behavior on opacity { NumberAnimation { duration: Motion.fast } }

        GlyphIcon {
            id: msgGlyph
            anchors.left: parent.left
            anchors.verticalCenter: parent.verticalCenter
            width: 17 * root.s
            height: 17 * root.s
            name: OsdMsg.icon.length > 0 ? OsdMsg.icon : "video"
            color: Theme.vermLit
            stroke: 1.7
        }

        Text {
            id: msgLabel
            anchors.left: msgGlyph.right
            anchors.leftMargin: 12 * root.s
            anchors.verticalCenter: parent.verticalCenter
            text: OsdMsg.text
            color: Theme.cream
            font.family: Theme.font
            font.pixelSize: 12 * root.s
            font.weight: Font.DemiBold
        }
    }

    Item {
        id: batteryRow
        anchors.fill: parent
        opacity: root.kind === "battery" ? 1 : 0
        visible: opacity > 0.01
        Behavior on opacity { NumberAnimation { duration: Motion.fast } }

        GlyphIcon {
            id: battGlyph
            anchors.left: parent.left
            anchors.verticalCenter: parent.verticalCenter
            width: 17 * root.s
            height: 17 * root.s
            name: "bolt"
            color: Theme.stateGood
            stroke: 1.7
        }

        Text {
            id: battPct
            anchors.right: parent.right
            anchors.verticalCenter: parent.verticalCenter
            width: 40 * root.s
            horizontalAlignment: Text.AlignRight
            text: Battery.pct + "%"
            color: Theme.stateGood
            font.family: Theme.font
            font.pixelSize: 11 * root.s
            font.weight: Font.DemiBold
            font.features: { "tnum": 1 }
        }

        Rectangle {
            anchors.left: battGlyph.right
            anchors.leftMargin: 12 * root.s
            anchors.right: battPct.left
            anchors.rightMargin: 12 * root.s
            anchors.verticalCenter: parent.verticalCenter
            height: 4 * root.s
            radius: 2 * root.s
            color: Theme.threadBg
            clip: true

            Rectangle {
                id: battFill
                anchors.left: parent.left
                anchors.top: parent.top
                anchors.bottom: parent.bottom
                width: parent.width * Battery.frac
                radius: parent.radius
                gradient: Gradient {
                    orientation: Gradient.Horizontal
                    GradientStop { position: 0.0; color: Theme.stateGood }
                    GradientStop { position: 1.0; color: Theme.stateGood }
                }
                Behavior on width { NumberAnimation { duration: Motion.fast } }

                Rectangle {
                    anchors.top: parent.top
                    anchors.bottom: parent.bottom
                    width: 34 * root.s
                    color: "transparent"
                    gradient: Gradient {
                        orientation: Gradient.Horizontal
                        GradientStop { position: 0.0; color: "#00ffffff" }
                        GradientStop { position: 0.5; color: "#55ffe6d6" }
                        GradientStop { position: 1.0; color: "#00ffffff" }
                    }

                    NumberAnimation on x {
                        from: -34 * root.s
                        to: battFill.width
                        duration: Motion.ms(1200)
                        loops: Animation.Infinite
                        running: root.kind === "battery" && Battery.charging
                    }
                }
            }
        }
    }

    Item {
        id: workspaceRow
        anchors.fill: parent
        opacity: root.kind === "workspace" ? 1 : 0
        visible: opacity > 0.01
        Behavior on opacity { NumberAnimation { duration: Motion.fast } }

        Workspaces {
            id: wsIndicator
            anchors.centerIn: parent
            screenName: root.screenName
            s: root.s
            enabled: false
            /** The hidden pill OSD controller is disabled, so stop it from
             *  spawning sh + hyprctl on every workspace event. The popup OSD
             *  stays enabled and keeps its watcher live for fresh dots. */
            watch: root.enabled
        }
    }

    Item {
        id: recordRow
        anchors.fill: parent
        opacity: root.kind === "record" ? 1 : 0
        visible: opacity > 0.01
        Behavior on opacity { NumberAnimation { duration: Motion.fast } }

        Rectangle {
            id: recGlyph
            anchors.left: parent.left
            anchors.verticalCenter: parent.verticalCenter
            width: 13 * root.s
            height: 13 * root.s
            radius: width / 2
            color: root.recordStarted ? Theme.verm : Theme.dim

            SequentialAnimation on opacity {
                running: root.recordStarted && root.kind === "record"
                loops: Animation.Infinite
                NumberAnimation { to: 0.4; duration: Motion.ms(500); easing.type: Easing.InOutSine }
                NumberAnimation { to: 1; duration: Motion.ms(500); easing.type: Easing.InOutSine }
            }
        }

        Text {
            anchors.left: recGlyph.right
            anchors.leftMargin: 13 * root.s
            anchors.right: parent.right
            anchors.verticalCenter: parent.verticalCenter
            text: root.recordStarted ? "Enregistrement demarre" : "Enregistrement arrete"
            color: Theme.cream
            font.family: Theme.font
            font.pixelSize: 11.5 * root.s
            font.weight: Font.DemiBold
            elide: Text.ElideRight
            maximumLineCount: 1
        }
    }
}
