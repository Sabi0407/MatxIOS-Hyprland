pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Effects
import Quickshell.Services.Mpris
import Quickshell.Bluetooth
import Quickshell.Io
import Quickshell.Widgets
import "../Singletons"
import "../components"
import "../lib/format.js" as Fmt

/**
 * Now-playing card. A small square cover floats detached on the left; the
 * middle stacks the source line, title, artist·album and the seek seam with
 * the transport controls; the right end carries three minimal live reads —
 * network speed, the first connected Bluetooth device with battery, and the
 * toggle that keeps the pill expanded. Nothing bleeds off the card and no
 * cover wash tints it, so the background stays the theme gradient. The seam's
 * brush head docks the pill's soul bead (Ame). Now-playing data comes from
 * [[Players]]; with several players running the source token glows into a
 * bubble that opens a picker.
 */
PillSurface {
    id: root

    /** Squared top corners when the pill is in strip mode; 0 = rounded everywhere. */
    property real topFlat: 0
    Behavior on topFlat { NumberAnimation { duration: Motion.morph; easing.type: Motion.easeMorph; easing.bezierCurve: Motion.morphCurve } }

    /** Pin state: the right-end toggle keeps the expanded pill open after the card closes. */
    property bool pinned: false

    signal requestPin()
    signal requestExpand()

    /**
     * With expandTo "media" the card is hover-driven in every auto-hide mode:
     * leaving it (past a small margin + grace window) closes the surface again
     * so the pill shrinks back to rest (or hides). Pinning disarms the guard.
     */
    Timer {
        id: leaveGuardT
        interval: 120
        onTriggered: root.requestClose()
    }

    HoverHandler {
        id: leaveGuard
        enabled: root.open && Flags.expandTo === "media" && !root.pinned
        margin: 10 * root.s
        onHoveredChanged: {
            if (enabled && !hovered)
                leaveGuardT.start();
            else if (enabled)
                leaveGuardT.stop();
        }
    }

    readonly property var player: Players.active
    readonly property bool hasPlayer: player !== null
    /** Aucun lecteur MPRIS mais une lecture Jellyfin vue par le serveur (Jellyfin Desktop ne s'annonce pas à MPRIS) : la carte l'affiche. */
    readonly property bool jelly: !Players.has && JellyNow.active
    /** Spotify : la pochette devient un disque vinyle (fixe). */
    readonly property bool vinyl: !jelly && player !== null && player !== undefined
        && (((player.desktopEntry || "") + " " + (player.identity || "")).toLowerCase().indexOf("spotify") >= 0)
    readonly property bool playing: jelly ? !JellyNow.paused : Players.playing
    readonly property string title: Players.has && Players.title ? Players.title : (jelly ? JellyNow.title : "Aucune lecture")
    readonly property string artist: Players.artist
    readonly property string album: Players.album
    readonly property bool live: Players.live
    readonly property string serviceLabel: Players.serviceLabel
    /** Logo de l'appli qui joue (jellyfin, youtube, spotify, mpv, telegram, vlc ; note de musique sinon), devant le nom de la source. */
    readonly property string brandName: jelly ? "jellyfin" : (Players.brand || "music")
    /** Logo de la source (Jellyfin, YouTube, Spotify…) : monochrome, comme le dock. */
    readonly property color brandColor: Theme.cream

    /** artist · album, whichever of the two exists */
    readonly property string sub: {
        if (jelly) return JellyNow.sub;
        var parts = [];
        if (root.artist.length > 0) parts.push(root.artist);
        if (root.album.length > 0) parts.push(root.album);
        return parts.join(" · ");
    }

    /** Loop toggle. MprisLoopState walks None -> Track -> Playlist -> None. */
    readonly property bool loopOk: hasPlayer && root.player.loopSupported && root.player.canControl
    readonly property bool loopNone: !hasPlayer || !root.loopOk || root.player.loopState === MprisLoopState.None
    readonly property bool loopTrack: hasPlayer && root.loopOk && root.player.loopState === MprisLoopState.Track
    function nextLoop() {
        if (!root.player)
            return;
        if (root.player.loopState === MprisLoopState.None)
            root.player.loopState = MprisLoopState.Track;
        else if (root.player.loopState === MprisLoopState.Track)
            root.player.loopState = MprisLoopState.Playlist;
        else
            root.player.loopState = MprisLoopState.None;
    }

    /** First connected Bluetooth device plus its battery, when BlueZ reports one. */
    readonly property var btDevices: (typeof Bluetooth !== "undefined" && Bluetooth && Bluetooth.devices) ? Bluetooth.devices.values : []
    readonly property var btConnected: {
        var out = [];
        for (var i = 0; i < root.btDevices.length; i++)
            if (root.btDevices[i] && root.btDevices[i].connected) out.push(root.btDevices[i]);
        return out;
    }
    readonly property var btPick: {
        var first = null;
        for (var i = 0; i < root.btConnected.length; i++) {
            var d = root.btConnected[i];
            if (!first)
                first = d;
            if (Fmt.batteryPct(d) >= 0)
                return d;
        }
        return first;
    }
    readonly property string btName: btPick ? (btPick.deviceName || btPick.name || "Appareil Bluetooth") : ""
    readonly property int btBat: btPick ? Fmt.batteryPct(btPick) : -1
    readonly property color btBatColor: root.btBat >= 50 ? Theme.cream : root.btBat >= 20 ? Theme.dim : Theme.vermDeep
    readonly property string btGlyph: {
        var icon = btPick ? (btPick.icon || "") : "";
        var n = btName.toLowerCase();
        switch (icon) {
        case "audio-headset":
        case "audio-headphones":
        case "audio-headset-mic":
            return "headphones";
        case "audio-card":
            return "speaker";
        case "audio-input-mic":
            return "mic";
        case "phone":
            return "phone";
        case "watch":
            return "watch";
        case "computer":
        case "laptop":
            return "computer";
        case "input-keyboard":
            return "keyboard";
        case "input-mouse":
        case "input-tablet":
            return "mouse";
        case "input-gaming":
            return "gamepad";
        case "tv":
            return "tv";
        case "printer":
        case "scanner":
        case "multifunction-printer":
            return "printer";
        case "camera-video":
        case "camera-photo":
            return "camera";
        }
        if (n.indexOf("earbud") >= 0 || n.indexOf("buds") >= 0 || n.indexOf("headphone") >= 0 || n.indexOf("headset") >= 0)
            return "headphones";
        if (n.indexOf("phone") >= 0 || n.indexOf("mobile") >= 0)
            return "phone";
        if (n.indexOf("watch") >= 0)
            return "watch";
        if (n.indexOf("keyboard") >= 0)
            return "keyboard";
        if (n.indexOf("mouse") >= 0)
            return "mouse";
        if (n.indexOf("speaker") >= 0)
            return "speaker";
        return "bluetooth";
    }

    /**
     * Art only decodes while this monitor's surface is open, keyed on the track
     * so a browser reusing one file path still reloads on a new song. The shared
     * url means every monitor shows the same cover, never a stale neighbour.
     */
    readonly property string coverSource: {
        if (!root.active)
            return "";
        var u = jelly ? JellyNow.art : Players.artUrl;
        if (u)
            return u.indexOf("file:") === 0 ? u + "#" + Players.trackKey : u;
        return Players.appIconFor(root.player);
    }
    /** Latched on first decode so the fallback glyph doesn't flash back while a track change reloads behind the retained cover. */
    property bool everReady: false
    onCoverSourceChanged: if (coverSource.length === 0) everReady = false

    readonly property real lengthSec: jelly ? JellyNow.len : Players.lengthSec
    readonly property real positionSec: jelly ? JellyNow.livePos : (hasPlayer ? player.position : 0)
    readonly property real playFrac: lengthSec > 0 ? Math.max(0, Math.min(1, positionSec / lengthSec)) : 0
    property real dragFrac: 0
    property bool dragging: false
    readonly property real frac: dragging ? dragFrac : playFrac

    /** Source picker is open; only reachable when more than one player runs. */
    property bool picking: false
    readonly property bool canPick: Players.pickable.length > 1
    onCanPickChanged: if (!canPick) picking = false
    onPickingChanged: if (picking) pickFlick.contentX = 0

    /** Card geometry tokens, all scaled to the monitor. */
    readonly property real pad: 12 * s
    readonly property real artSize: 88 * s
    readonly property real artMargin: 16 * s
    readonly property real gapArt: 10 * s
    readonly property real textX: root.artMargin + root.artSize + root.gapArt
    /** Sans appareil Bluetooth, la colonne de droite se réduit au chevron : pochette et texte se décalent vers le centre de la carte. */
    property real centerShift: 0
    /** Taille voulue de la carte : sans Bluetooth la colonne de droite se réduit au chevron, la carte rétrécit pour ne plus laisser de vide. */
    readonly property real desiredW: (root.btName.length > 0 ? 470 : 358) * s
    readonly property real desiredH: 112 * s
    Behavior on centerShift { NumberAnimation { duration: Motion.standard; easing.type: Motion.easeStandard } }
    readonly property real textColW: 190 * s
    readonly property real railW: (root.btName.length > 0 ? 96 : 22) * s
    readonly property real railInset: (root.btName.length > 0 ? 24 : 16) * s

    property real sealPulse: 0

    readonly property point seamHead: {
        void root.width;
        void root.height;
        void root.frac;
        void stroke.x;
        void stroke.width;
        return stroke.mapToItem(root, stroke.headX, stroke.headY);
    }
    readonly property real seamHeadX: seamHead.x
    readonly property real seamHeadY: seamHead.y

    ameForm: "seam"
    amePoint: Qt.point(seamHeadX, seamHeadY)

    function mix(a, b, t) {
        return Qt.rgba(a.r + (b.r - a.r) * t, a.g + (b.g - a.g) * t, a.b + (b.b - a.b) * t, 1);
    }

    onTitleChanged: if (playing && active) pulseAnim.restart()

    Timer {
        interval: 500
        running: root.active && root.playing
        repeat: true
        onTriggered: if (root.player) root.player.positionChanged();
    }

    onActiveChanged: {
        if (!active)
            picking = false;
    }

    SequentialAnimation {
        id: pulseAnim
        NumberAnimation { target: root; property: "sealPulse"; to: 1; duration: Motion.fast; easing.type: Motion.easeStandard }
        NumberAnimation { target: root; property: "sealPulse"; to: 0; duration: Motion.standard; easing.type: Motion.easeStandard }
    }

    component RailLine: Row {
        id: line

        required property string glyph
        required property string label
        required property color labelColor
        property string badge: ""
        property color badgeColor: Theme.cream
        property real gap: 6
        property real s: 1

        width: infoStack.width
        height: 15 * line.s
        spacing: line.gap * line.s

        GlyphIcon {
            anchors.verticalCenter: parent.verticalCenter
            width: 12 * line.s
            height: 12 * line.s
            name: line.glyph
            color: Theme.iconDim
        }

        Text {
            anchors.verticalCenter: parent.verticalCenter
            width: Math.max(0, parent.width - (12 + line.gap) * line.s - (line.badge.length > 0 ? 27 * line.s : 0))
            text: line.label
            elide: Text.ElideRight
            color: line.labelColor
            font.family: Theme.font
            font.pixelSize: 10 * line.s
            font.features: { "tnum": 1 }
        }

        Text {
            anchors.verticalCenter: parent.verticalCenter
            visible: line.badge.length > 0
            width: 22 * line.s
            text: line.badge
            horizontalAlignment: Text.AlignRight
            color: line.badgeColor
            font.family: Theme.font
            font.pixelSize: 10 * line.s
            font.weight: Font.DemiBold
            font.features: { "tnum": 1 }
        }
    }

    component KanjiSkip: Item {
        id: skip

        property bool can: false
        property string kanjiText: ""
        property string icon: ""
        signal activated()

        anchors.verticalCenter: parent.verticalCenter
        implicitWidth: 15 * root.s
        implicitHeight: 15 * root.s
        opacity: skip.can ? 1 : 0.4
        Behavior on opacity { NumberAnimation { duration: Motion.fast } }


        GlyphIcon {
            anchors.centerIn: parent
            width: 14 * root.s
            height: 14 * root.s
            name: skip.icon
            color: skipArea.containsMouse ? Theme.cream : Theme.dim
            Behavior on color { ColorAnimation { duration: Motion.fast } }
        }

        MouseArea {
            id: skipArea
            anchors.fill: parent
            anchors.margins: -7 * root.s
            hoverEnabled: true
            enabled: skip.can
            cursorShape: Qt.PointingHandCursor
            onClicked: skip.activated()
        }
    }

    component ArtDot: ClippingRectangle {
        id: dot
        property string url: ""
        width: 10 * root.s
        height: 10 * root.s
        radius: width / 2
        color: Theme.tileBg
        Image {
            anchors.fill: parent
            source: dot.url
            sourceSize: Qt.size(Math.ceil(width * 2), Math.ceil(height * 2))
            fillMode: Image.PreserveAspectCrop
            asynchronous: true
            visible: status === Image.Ready
        }
    }

    /** Fond de la carte : même verre que l'île (dégradé de la palette, suit Ui.fillAlpha). */
    Rectangle {
        id: card
        anchors.fill: parent
        radius: Ui.shape(20) * root.s
        topLeftRadius: radius * (1 - root.topFlat)
        topRightRadius: radius * (1 - root.topFlat)
        border.width: 1
        border.color: Ui.liquid ? "transparent" : Theme.frameBorder
        // Verre liquide : le corps de l'île porte déjà le verre et son liseré, un second fond ici doublerait l'opacité (carte plus sombre que les autres surfaces).
        gradient: Gradient {
            GradientStop { position: 0.0; color: Ui.liquid ? "transparent" : Ui.fillTop }
            GradientStop { position: 1.0; color: Ui.liquid ? "transparent" : (Ui.flat ? Ui.fillTop : Ui.fillBot) }
        }
    }

    /** Verre liquide uniquement : pochette floue en fond de carte (voile de sa couleur, fondu au changement de morceau) ; un voile de la couleur du fond garde le texte lisible. */
    ClippingRectangle {
        id: blurBg
        anchors.fill: card
        radius: card.radius
        topLeftRadius: card.topLeftRadius
        topRightRadius: card.topRightRadius
        color: "transparent"
        visible: Ui.liquid && root.active && root.everReady
        CrossImage {
            anchors.fill: parent
            source: root.everReady ? root.coverSource : ""
            sourceW: 96
            sourceH: 96
            duration: 600
            opacity: 0.40
            layer.enabled: blurBg.visible
            layer.effect: MultiEffect { blurEnabled: true; blur: 1.0; blurMax: 48; saturation: 0.15 }
        }
        Rectangle {
            anchors.fill: parent
            color: Qt.alpha(Theme.cardTop, 0.35)
        }
    }

    /** Square cover floating detached from every edge. */
    Item {
        id: art
        anchors.left: parent.left
        anchors.leftMargin: root.artMargin + root.centerShift
        anchors.verticalCenter: parent.verticalCenter
        width: root.artSize
        height: root.artSize

        ClippingRectangle {
            anchors.fill: parent
            visible: !root.vinyl
            radius: Ui.shape(18) * root.s
            color: Theme.tileBg
            border.width: 1
            border.color: Theme.frameBorder

            Rectangle {
                anchors.fill: parent
                color: Theme.tileBg
                visible: !root.everReady
            }

            /** Fondu enchaîné d'une pochette à l'autre (CrossImage). */
            CrossImage {
                id: cover
                anchors.fill: parent
                source: root.coverSource
                sourceW: Math.ceil(width * 2)
                sourceH: Math.ceil(height * 2)
                onReady: root.everReady = true
                onFailed: root.everReady = false
            }
        }

        /** Mode vinyle : disque noir à sillons, étiquette = pochette. */
        Item {
            id: vinylDisc
            anchors.left: parent.left
            anchors.verticalCenter: parent.verticalCenter
            width: parent.width * 0.88
            height: width
            visible: root.vinyl
            Rectangle {
                anchors.fill: parent
                radius: width / 2
                color: "#101010"
                border.width: 1
                border.color: Qt.rgba(1, 1, 1, 0.16)
            }
            Repeater {
                model: [0.90, 0.80, 0.70, 0.60]
                delegate: Rectangle {
                    required property real modelData
                    anchors.centerIn: parent
                    width: parent.width * modelData
                    height: width
                    radius: width / 2
                    color: "transparent"
                    border.width: 1
                    border.color: Qt.rgba(1, 1, 1, 0.07)
                }
            }
            ClippingRectangle {
                anchors.centerIn: parent
                width: parent.width * 0.46
                height: width
                radius: width / 2
                color: Theme.verm
                Image {
                    anchors.fill: parent
                    source: root.vinyl ? root.coverSource : ""
                    sourceSize: Qt.size(Math.ceil(width * 2), Math.ceil(height * 2))
                    fillMode: Image.PreserveAspectCrop
                    asynchronous: true
                    retainWhileLoading: true
                    cache: String(source).indexOf("file:") !== 0
                    visible: status === Image.Ready
                }
            }
            Rectangle {
                anchors.centerIn: parent
                width: parent.width * 0.07
                height: width
                radius: width / 2
                color: Theme.tileBg
                border.width: 1
                border.color: Qt.rgba(0, 0, 0, 0.5)
            }
        }
        /** Reflet fixe par-dessus le disque (ne tourne pas). */
        Rectangle {
            anchors.fill: vinylDisc
            visible: root.vinyl
            radius: width / 2
            color: "transparent"
            gradient: Gradient {
                orientation: Gradient.Horizontal
                GradientStop { position: 0.0; color: Qt.rgba(1, 1, 1, 0.10) }
                GradientStop { position: 0.45; color: "transparent" }
                GradientStop { position: 1.0; color: Qt.rgba(1, 1, 1, 0.04) }
            }
        }

        /** La branche (bras de lecture) : pivot en haut à droite ; elle se pose sur le disque en lecture, se relève en pause. */
        Item {
            id: tonearm
            visible: root.vinyl
            readonly property real pivotX: art.width * 0.95
            readonly property real pivotY: art.height * 0.07
            x: 0; y: 0; width: art.width; height: art.height
            Item {
                id: armBar
                width: art.width * 0.64
                height: 5 * root.s
                x: tonearm.pivotX - width
                y: tonearm.pivotY - height / 2
                transformOrigin: Item.Right
                rotation: root.playing ? -19 : -88
                Behavior on rotation { NumberAnimation { duration: Motion.ms(700); easing.type: Easing.OutBack; easing.overshoot: 0.8 } }
                Rectangle {
                    anchors.verticalCenter: parent.verticalCenter
                    anchors.left: parent.left
                    anchors.right: parent.right
                    height: 2.4 * root.s
                    radius: height / 2
                    color: Qt.rgba(0.86, 0.86, 0.86, 0.95)
                }
                Rectangle {
                    // tête de lecture
                    anchors.verticalCenter: parent.verticalCenter
                    anchors.left: parent.left
                    anchors.leftMargin: -1 * root.s
                    width: 8 * root.s
                    height: 5 * root.s
                    radius: 1.5 * root.s
                    color: Theme.verm
                }
            }
            Rectangle {
                // socle du pivot
                x: tonearm.pivotX - width / 2
                y: tonearm.pivotY - height / 2
                width: 9 * root.s
                height: width
                radius: width / 2
                color: Qt.rgba(0.30, 0.30, 0.30, 1)
                border.width: 1.5 * root.s
                border.color: Qt.rgba(0.86, 0.86, 0.86, 0.95)
            }
        }

        /** No art yet: a small equalizer while playing, a note glyph otherwise. */
        Item {
            anchors.fill: parent
            visible: !root.everReady && !root.vinyl

            Row {
                id: eq
                anchors.centerIn: parent
                spacing: 3 * root.s
                visible: root.playing
                /** Les barres suivent le vrai son (AudioLevel) tant que la carte est ouverte. */
                readonly property bool live: eq.visible && root.active
                onLiveChanged: AudioLevel.want("mediaSurface", live)
                Component.onDestruction: AudioLevel.want("mediaSurface", false)

                Repeater {
                    model: 4
                    delegate: Rectangle {
                        required property int index
                        width: 3 * root.s
                        height: (4 + 16 * (AudioLevel.levels[index] || 0)) * root.s
                        anchors.verticalCenter: parent.verticalCenter
                        radius: width / 2
                        color: Theme.vermLit
                        Behavior on height { NumberAnimation { duration: 70 } }
                    }
                }
            }

            GlyphIcon {
                anchors.centerIn: parent
                width: 24 * root.s
                height: 24 * root.s
                name: "music"
                color: Theme.subtle
                visible: !root.playing
            }
        }
    }

    /** Right-end rail: connected bluetooth device with power, expand toggle (the internet speed lives in its own bubble outside the island). */
    Item {
        id: infoStack
        anchors.right: parent.right
        anchors.rightMargin: root.railInset
        anchors.verticalCenter: parent.verticalCenter
        width: root.railW
        height: infoCol.height

        Column {
            id: infoCol
            anchors.left: parent.left
            anchors.right: parent.right
            spacing: 14 * root.s

            RailLine {
                // Seulement quand un appareil Bluetooth est connecté (plus de « Non connecté »).
                visible: root.btName.length > 0
                s: root.s
                glyph: root.btGlyph
                gap: 5
                label: root.btName.length > 0 ? root.btName : "Non connecté"
                labelColor: root.btName.length > 0 ? Theme.dim : Theme.subtle
                badge: root.btBat >= 0 ? root.btBat + "%" : ""
                badgeColor: root.btBatColor
            }

            /** Étendre : chevron nu, même traitement que les commandes de la carte (précédent / suivant / boucle) : pas de pastille, gris qui s'éclaircit au survol. */
            Item {
                id: expandBtn
                x: infoStack.width - width
                width: 22 * root.s
                height: 22 * root.s
                GlyphIcon {
                    anchors.centerIn: parent
                    width: 15 * root.s
                    height: 15 * root.s
                    name: "chevron-down"
                    color: expandArea.containsMouse ? Theme.cream : Theme.dim
                    stroke: 1.9
                    scale: expandArea.pressed ? 0.88 : (expandArea.containsMouse ? 1.12 : 1)
                    Behavior on color { ColorAnimation { duration: Motion.fast } }
                    Behavior on scale { NumberAnimation { duration: Motion.ms(140); easing.type: Easing.OutBack } }
                }
                MouseArea {
                    id: expandArea
                    anchors.fill: parent
                    anchors.margins: -5 * root.s
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: root.requestExpand()
                }
                Tooltip { s: root.s; placement: "below"; align: "right"; title: "Étendre"; show: expandArea.containsMouse }
            }
        }
    }

    Column {
        id: textCol
        anchors.verticalCenter: parent.verticalCenter
        anchors.left: parent.left
        anchors.leftMargin: root.textX + root.centerShift
        width: root.textColW
        spacing: 3 * root.s

        /** Source line: plain service, or the glowing picker bubble when several players run. */
        Item {
            id: srcHeader
            anchors.left: parent.left
            anchors.right: parent.right
            height: root.picking ? 22 * root.s : 12 * root.s

            Item {
                id: infoRow
                anchors.fill: parent
                visible: opacity > 0.01
                opacity: root.picking ? 0 : 1
                Behavior on opacity { NumberAnimation { duration: Motion.fast } }

                GlyphIcon {
                    id: srcLogo
                    anchors.left: parent.left
                    anchors.verticalCenter: parent.verticalCenter
                    visible: !root.canPick && root.serviceLabel.length > 0
                    width: 11 * root.s
                    height: 11 * root.s
                    forceMaterial: true
                    name: root.brandName
                    color: root.brandColor
                    stroke: 1.9
                }
                Text {
                    id: plainSource
                    anchors.left: srcLogo.visible ? srcLogo.right : parent.left
                    anchors.leftMargin: srcLogo.visible ? 4 * root.s : 0
                    anchors.verticalCenter: parent.verticalCenter
                    visible: !root.canPick && root.serviceLabel.length > 0
                    text: root.serviceLabel
                    color: Theme.dim
                    font.family: Theme.font
                    font.pixelSize: 10 * root.s
                }

                Rectangle {
                    id: srcBubble
                    anchors.left: parent.left
                    anchors.verticalCenter: parent.verticalCenter
                    visible: root.canPick
                    height: 14 * root.s
                    width: bubbleRow.width + 12 * root.s
                    radius: height / 2
                    color: Qt.alpha(Theme.verm, 0.16)
                    border.width: 1
                    border.color: Qt.alpha(Theme.vermLit, 0.45 + 0.35 * glow)

                    property real glow: 0
                    SequentialAnimation on glow {
                        running: srcBubble.visible && !root.picking
                        loops: Animation.Infinite
                        NumberAnimation { to: 1; duration: Motion.ms(1300); easing.type: Easing.InOutSine }
                        NumberAnimation { to: 0; duration: Motion.ms(1300); easing.type: Easing.InOutSine }
                    }

                    Row {
                        id: bubbleRow
                        anchors.centerIn: parent
                        spacing: 4 * root.s
                        ArtDot {
                            anchors.verticalCenter: parent.verticalCenter
                            url: Players.artUrlFor(root.player)
                        }
                        Text {
                            anchors.verticalCenter: parent.verticalCenter
                            text: root.serviceLabel
                            color: Theme.cream
                            font.family: Theme.font
                            font.pixelSize: 10 * root.s
                            font.weight: Font.DemiBold
                        }
                        Text {
                            anchors.verticalCenter: parent.verticalCenter
                            text: "▾"
                            color: Theme.vermLit
                            font.pixelSize: 10 * root.s
                        }
                    }

                    MouseArea {
                        anchors.fill: parent
                        anchors.margins: -5 * root.s
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: root.picking = true
                    }
                }

            }

            Flickable {
                id: pickFlick
                anchors.fill: parent
                clip: true
                visible: opacity > 0.01
                opacity: root.picking ? 1 : 0
                Behavior on opacity { NumberAnimation { duration: Motion.fast } }
                contentWidth: pickRow.width
                contentHeight: height
                flickableDirection: Flickable.HorizontalFlick
                boundsBehavior: Flickable.StopAtBounds

                WheelHandler {
                    acceptedDevices: PointerDevice.Mouse | PointerDevice.TouchPad
                    onWheel: (e) => {
                        var step = e.angleDelta.y !== 0 ? e.angleDelta.y : e.angleDelta.x;
                        var max = Math.max(0, pickFlick.contentWidth - pickFlick.width);
                        pickFlick.contentX = Math.max(0, Math.min(max, pickFlick.contentX - step));
                    }
                }

                Row {
                    id: pickRow
                    height: pickFlick.height
                    spacing: 7 * root.s

                    Repeater {
                        model: root.picking ? Players.pickable : []
                        delegate: Rectangle {
                            id: bub
                            required property var modelData
                            readonly property bool isActive: modelData === Players.active
                            anchors.verticalCenter: parent.verticalCenter
                            height: 20 * root.s
                            width: bubInner.width + 14 * root.s
                            radius: 8 * root.s
                            color: isActive ? Qt.alpha(Theme.verm, 0.2) : Qt.alpha(Theme.cream, 0.045)
                            border.width: 1
                            border.color: isActive ? Theme.vermLit : Qt.alpha(Theme.cream, 0.12)

                            Row {
                                id: bubInner
                                anchors.centerIn: parent
                                spacing: 5 * root.s
                                ArtDot {
                                    anchors.verticalCenter: parent.verticalCenter
                                    url: Players.artUrlFor(bub.modelData)
                                }
                                Text {
                                    anchors.verticalCenter: parent.verticalCenter
                                    text: Players.labelOf(bub.modelData)
                                    color: bub.isActive ? Theme.bright : Theme.dim
                                    font.family: Theme.font
                                    font.pixelSize: 10 * root.s
                                    font.weight: Font.DemiBold
                                }
                            }

                            MouseArea {
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: {
                                    Players.switchTo(bub.modelData);
                                    root.picking = false;
                                }
                            }
                        }
                    }
                }
            }
        }

        Marquee {
            id: titleLbl
            anchors.left: parent.left
            anchors.right: parent.right
            text: root.title
            color: Theme.cream
            pixelSize: 12.5 * root.s
            weight: Font.DemiBold
            active: root.active
        }

        Marquee {
            id: subLbl
            anchors.left: parent.left
            anchors.right: parent.right
            text: root.sub
            color: Theme.dim
            pixelSize: 10 * root.s
            active: root.active
            visible: text.length > 0
        }

        /** Seek row: position, the progress line, duration, loop toggle. */
        Item {
            id: seekRow
            anchors.left: parent.left
            anchors.right: parent.right
            height: 12 * root.s

            Text {
                id: posLbl
                visible: !root.live
                anchors.left: parent.left
                anchors.verticalCenter: parent.verticalCenter
                text: Fmt.fmtDuration(root.dragging ? root.dragFrac * root.lengthSec : root.positionSec)
                color: Theme.dim
                font.family: Theme.font
                font.pixelSize: 10 * root.s
                font.features: { "tnum": 1 }
            }

            /** Loop chip: Off / Track (single-repeat / Playlist. */
            Item {
                id: loopBtn
                anchors.right: parent.right
                anchors.verticalCenter: parent.verticalCenter
                width: 15 * root.s
                height: 15 * root.s
                visible: root.loopOk
                opacity: root.loopNone ? 0.5 : 1
                Behavior on opacity { NumberAnimation { duration: Motion.fast } }

                Rectangle {
                    anchors.fill: parent
                    radius: 4 * root.s
                    color: loopArea.containsMouse ? Theme.frameBg : "transparent"
                    border.width: 1
                    border.color: loopArea.containsMouse
                        ? Theme.frameBorder
                        : (root.loopNone ? "transparent" : Qt.alpha(Theme.vermLit, root.loopTrack ? 0.5 : 0.8))
                }


                GlyphIcon {
                    anchors.centerIn: parent
                    width: 11 * root.s
                    height: 11 * root.s
                    name: "refresh"
                    color: root.loopNone ? Theme.dim : Theme.vermLit
                    Behavior on color { ColorAnimation { duration: Motion.fast } }
                }

                Rectangle {
                    id: oneBadge
                    anchors.top: parent.top
                    anchors.right: parent.right
                    anchors.topMargin: -2 * root.s
                    anchors.rightMargin: -2 * root.s
                    width: 5 * root.s
                    height: 5 * root.s
                    radius: width / 2
                    color: Theme.vermDeep
                    border.width: 1
                    border.color: Theme.cardTop
                    visible: root.loopTrack
                }

                MouseArea {
                    id: loopArea
                    anchors.fill: parent
                    anchors.margins: -5 * root.s
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: root.nextLoop()
                }
            }

            Text {
                id: durLbl
                visible: !root.live
                anchors.right: loopBtn.visible ? loopBtn.left : parent.right
                anchors.rightMargin: loopBtn.visible ? 7 * root.s : 0
                anchors.verticalCenter: parent.verticalCenter
                text: Fmt.fmtDuration(root.lengthSec)
                color: Theme.dim
                font.family: Theme.font
                font.pixelSize: 10 * root.s
                font.features: { "tnum": 1 }
            }

            /** En direct : plus de temps ni de vague, un point rouge qui pulse et « DIRECT ». */
            Row {
                id: liveTag
                visible: root.live
                anchors.left: parent.left
                anchors.verticalCenter: parent.verticalCenter
                spacing: 6 * root.s
                Rectangle {
                    id: liveDot
                    anchors.verticalCenter: parent.verticalCenter
                    width: 7 * root.s
                    height: width
                    radius: width / 2
                    color: Theme.stateBad
                    SequentialAnimation on opacity {
                        running: liveTag.visible && root.playing
                        loops: Animation.Infinite
                        NumberAnimation { from: 1; to: 0.3; duration: Motion.ms(800); easing.type: Easing.InOutSine }
                        NumberAnimation { from: 0.3; to: 1; duration: Motion.ms(800); easing.type: Easing.InOutSine }
                        onRunningChanged: if (!running) liveDot.opacity = 1
                    }
                }
                Text {
                    anchors.verticalCenter: parent.verticalCenter
                    text: "DIRECT"
                    color: Theme.stateBad
                    font.family: Theme.font
                    font.pixelSize: 10 * root.s
                    font.weight: Font.Bold
                    font.letterSpacing: 1.2 * root.s
                }
            }

            Canvas {
                id: stroke
                visible: !root.live
                anchors.left: posLbl.right
                anchors.leftMargin: 7 * root.s
                anchors.right: durLbl.left
                anchors.rightMargin: 7 * root.s
                anchors.verticalCenter: parent.verticalCenter
                height: 11 * root.s

                readonly property real inset: 3 * root.s
                readonly property real usable: Math.max(1, width - 2 * inset)
                property real targetF: root.frac
                property real lastFrac: 0
                property real drawF: targetF
                readonly property real headX: inset + drawF * usable
                readonly property real headY: height / 2

                Behavior on drawF {
                    enabled: Math.abs(root.frac - stroke.lastFrac) < 0.02
                    NumberAnimation { duration: Math.round(500 * Motion.mult); easing.type: Easing.Linear }
                }
                onTargetFChanged: Qt.callLater(() => { stroke.lastFrac = root.frac; })

                /** Material : la partie lue ondule (vague qui avance en lecture, s'aplatit en pause) ; autres styles : trait droit. */
                readonly property bool wavy: Ui.material
                property real phase: 0
                property real amp: root.playing ? 1 : 0
                Behavior on amp { NumberAnimation { duration: Motion.standard; easing.type: Motion.easeStandard } }
                onAmpChanged: if (wavy) requestPaint()
                onWavyChanged: requestPaint()
                Timer {
                    interval: 40
                    repeat: true
                    running: stroke.wavy && stroke.visible && root.active && root.playing
                    onTriggered: { stroke.phase = (stroke.phase + 0.22) % (Math.PI * 2); stroke.requestPaint(); }
                }

                onDrawFChanged: requestPaint()
                onWidthChanged: requestPaint()
                onVisibleChanged: if (visible) requestPaint()

                onPaint: {
                    const ctx = getContext("2d");
                    ctx.reset();
                    if (width <= 0 || height <= 0)
                        return;
                    const cy = height / 2;
                    const hx = headX;
                    ctx.lineCap = "round";
                    ctx.lineJoin = "round";
                    // reste de la piste
                    ctx.strokeStyle = Theme.border;
                    ctx.lineWidth = 2.5 * root.s;
                    ctx.beginPath();
                    ctx.moveTo(Math.min(hx + 3 * root.s, width - inset), cy);
                    ctx.lineTo(width - inset, cy);
                    ctx.stroke();
                    if (drawF <= 0.002)
                        return;
                    // partie jouée
                    ctx.strokeStyle = Theme.verm;
                    ctx.lineWidth = 3 * root.s;
                    ctx.beginPath();
                    if (wavy && amp > 0.01) {
                        // onde : amplitude qui retombe à 0 vers la tête pour s'y raccorder, qui monte depuis le début
                        const A = 2.3 * root.s * amp, k = Math.PI * 2 / (15 * root.s), edge = 9 * root.s;
                        ctx.moveTo(inset, cy);
                        for (let x = inset; x <= hx; x += 1.5 * root.s) {
                            const t = Math.min(1, (x - inset) / edge, (hx - x) / edge);
                            ctx.lineTo(x, cy + A * t * Math.sin(k * (x - inset) - phase));
                        }
                        ctx.lineTo(hx, cy);
                    } else {
                        ctx.moveTo(inset, cy);
                        ctx.lineTo(hx, cy);
                    }
                    ctx.stroke();
                    // tête
                    ctx.fillStyle = Theme.verm;
                    if (wavy) {
                        // Material : poignée verticale
                        const hw = 3.2 * root.s, hh = 10 * root.s, rr = hw / 2;
                        ctx.beginPath();
                        ctx.moveTo(hx - rr, cy - hh / 2 + rr);
                        ctx.arc(hx, cy - hh / 2 + rr, rr, Math.PI, 0);
                        ctx.lineTo(hx + rr, cy + hh / 2 - rr);
                        ctx.arc(hx, cy + hh / 2 - rr, rr, 0, Math.PI);
                        ctx.closePath();
                        ctx.fill();
                    } else {
                        ctx.beginPath();
                        ctx.arc(hx, cy, 2.4 * root.s, 0, Math.PI * 2);
                        ctx.fill();
                    }
                }

                MouseArea {
                    id: seekArea
                    anchors.fill: parent
                    anchors.margins: -8 * root.s
                    enabled: root.hasPlayer && root.player.canSeek && root.player.positionSupported && root.lengthSec > 0 && !root.live
                    cursorShape: Qt.PointingHandCursor
                    function fracAt(mx) {
                        return Math.max(0, Math.min(1, (mx - 8 * root.s - stroke.inset) / stroke.usable));
                    }
                    onPressed: (e) => {
                        root.dragFrac = fracAt(e.x);
                        root.dragging = true;
                    }
                    onPositionChanged: (e) => { if (pressed) root.dragFrac = fracAt(e.x); }
                    onReleased: {
                        if (root.player)
                            root.player.position = root.dragFrac * root.lengthSec;
                        root.dragging = false;
                    }
                }
            }
        }

        /** Transport: kanji-skip, the play/pause seal, kanji-next. */
        Row {
            anchors.horizontalCenter: parent.horizontalCenter
            spacing: 12 * root.s
            height: 20 * root.s

            KanjiSkip {
                kanjiText: "前"
                icon: "prev"
                can: root.jelly || (root.hasPlayer && root.player.canGoPrevious)
                onActivated: { if (root.jelly) JellyNow.prev(); else if (root.player) root.player.previous(); }
            }

            Rectangle {
                id: seal
                anchors.verticalCenter: parent.verticalCenter
                width: 18 * root.s
                height: 18 * root.s
                radius: 4 * root.s
                rotation: -1.5
                scale: 1 + 0.08 * root.sealPulse

                property real sat: root.playing ? 1 : 0
                Behavior on sat { NumberAnimation { duration: Motion.fast; easing.type: Motion.easeStandard } }

                opacity: (sealArea.enabled ? 1 : 0.4) * (0.75 + 0.25 * sat)
                Behavior on opacity { NumberAnimation { duration: Motion.fast } }

                border.width: 1
                border.color: Qt.alpha(Theme.vermLit, 0.4 + 0.4 * root.sealPulse)
                gradient: Gradient {
                    GradientStop { position: 0.0; color: Ui.flat ? (root.mix(Theme.verm, Theme.tileBg, 0.55 - 0.27 * seal.sat)) : (root.mix(Theme.verm, Theme.tileBg, 0.55 - 0.27 * seal.sat)) }
                    GradientStop { position: 1.0; color: Ui.flat ? (root.mix(Theme.verm, Theme.tileBg, 0.55 - 0.27 * seal.sat)) : (root.mix(Theme.vermDeep, Theme.tileBg, 0.55 - 0.27 * seal.sat)) }
                }


                GlyphIcon {
                    anchors.centerIn: parent
                    width: 11 * root.s
                    height: 11 * root.s
                    name: root.playing ? "pause" : "play"
                    color: Theme.bright
                }

                MouseArea {
                    id: sealArea
                    anchors.fill: parent
                    anchors.margins: -4 * root.s
                    hoverEnabled: true
                    enabled: root.jelly || (root.hasPlayer && root.player.canTogglePlaying)
                    cursorShape: Qt.PointingHandCursor
                    onClicked: { if (root.jelly) JellyNow.toggle(); else if (root.player) root.player.togglePlaying(); }
                }
            }

            KanjiSkip {
                kanjiText: "次"
                icon: "next"
                can: root.jelly || (root.hasPlayer && root.player.canGoNext)
                onActivated: { if (root.jelly) JellyNow.next(); else if (root.player) root.player.next(); }
            }

            KanjiSkip {
                kanjiText: "止"
                icon: "stop"
                can: root.jelly || (root.hasPlayer && root.player.canControl)
                onActivated: { if (root.jelly) JellyNow.stop(); else if (root.player) root.player.stop(); }
            }
        }
    }
}