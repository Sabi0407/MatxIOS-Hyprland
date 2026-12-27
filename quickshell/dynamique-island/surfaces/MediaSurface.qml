pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Effects
import Quickshell.Services.Mpris
import Quickshell.Bluetooth
import Quickshell.Widgets
import "../Singletons"
import "../components"
import "../lib/format.js" as Fmt

/**
 * Lecture en cours (clic sur la pochette de la carte de survol) : une case avec la pochette (tourne-disque pour Spotify), le titre et
 * la barre de lecture, puis une case par commande. Plusieurs lecteurs : une rangée de filtres pour passer de l'un à l'autre. Sans
 * lecteur MPRIS, la lecture Jellyfin vue par le serveur (Jellyfin Desktop ne s'annonce pas à MPRIS).
 */
PillSurface {
    id: root

    mTop: 15
    mLeft: 17
    mRight: 17
    mBottom: 13
    titled: true
    implicitHeight: content.implicitHeight

    /** L'île reste ouverte (« Étendre ») : quitter la carte ne la ferme plus. */
    property bool pinned: false
    signal requestExpand()

    readonly property var player: Players.active
    readonly property bool has: player !== null && player !== undefined
    readonly property bool jelly: !Players.has && JellyNow.active
    readonly property bool vinyl: !jelly && Players.brand === "spotify"
    readonly property bool playing: jelly ? !JellyNow.paused : Players.playing
    readonly property bool live: !jelly && Players.live
    readonly property string title: jelly ? JellyNow.title : (Players.title || "Aucune lecture")
    readonly property string sub: jelly ? JellyNow.sub : [Players.artist, Players.album].filter(function (t) { return t; }).join(" · ")
    readonly property string source: jelly ? "Jellyfin" : Players.serviceLabel

    /** Relue à chaque morceau (un navigateur réutilise le même fichier) et seulement quand la carte est ouverte. */
    readonly property string coverSource: {
        if (!root.active) return "";
        var u = jelly ? JellyNow.art : Players.artUrl;
        return u ? (u.indexOf("file:") === 0 ? u + "#" + Players.trackKey : u) : Players.appIconFor(root.player);
    }
    /** Gardé pendant un changement de morceau : le dessin de repli ne clignote pas. */
    property bool everReady: false
    onCoverSourceChanged: if (coverSource.length === 0) everReady = false

    readonly property real lengthSec: jelly ? JellyNow.len : Players.lengthSec
    readonly property real positionSec: jelly ? JellyNow.livePos : Players.livePos
    property bool dragging: false
    property real dragFrac: 0
    readonly property real frac: dragging ? dragFrac : lengthSec > 0 ? Math.max(0, Math.min(1, positionSec / lengthSec)) : 0

    readonly property bool loopOk: !jelly && has && player.loopSupported && player.canControl
    readonly property int loopState: loopOk ? player.loopState : MprisLoopState.None

    /** Casque ou enceinte Bluetooth connecté. */
    readonly property var speaker: {
        var l = Bluetooth.devices ? Bluetooth.devices.values : [];
        for (var i = 0; i < l.length; i++)
            if (l[i] && l[i].connected && (l[i].icon || "").indexOf("audio") === 0) return l[i];
        return null;
    }

    readonly property real coverS: 72 * s
    readonly property real pad: 10 * s
    /** Place de la pochette dans l'île : [[FlyArt]] y fait atterrir celle de la carte de survol. */
    readonly property rect coverRect: Qt.rect(mLeft * s + pad, mTop * s + now.y + pad, coverS, coverS)

    // Ouverte au survol ou au clic : la carte se referme peu après que la souris l'a quittée.
    Timer { id: leave; interval: 120; onTriggered: root.requestClose() }
    HoverHandler {
        enabled: root.open && Flags.expandTo === "media" && !root.pinned
        // 10 px autour de l'île (les marges de la page comprises)
        margin: 27 * root.s
        onHoveredChanged: {
            if (enabled && !hovered) leave.start();
            else leave.stop();
        }
    }

    component Command: Case {
        id: cmd
        property string icon: ""
        property bool can: true
        property string badge: ""
        s: root.s
        width: (buttons.width - (buttons.count - 1) * buttons.spacing) / buttons.count
        height: 36 * root.s
        radius: 14 * root.s
        clickable: can
        opacity: can ? 1 : 0.4
        Behavior on opacity { NumberAnimation { duration: Motion.fast } }
        GlyphIcon {
            anchors.centerIn: parent
            width: 15 * root.s
            height: 15 * root.s
            name: cmd.icon
            color: Theme.cream
            stroke: 1.9
        }
        Text {
            anchors.centerIn: parent
            anchors.horizontalCenterOffset: 12 * root.s
            anchors.verticalCenterOffset: -6 * root.s
            text: cmd.badge
            color: Theme.cream
            font.family: Theme.font
            font.pixelSize: 10 * root.s
            font.weight: Font.DemiBold
        }
    }

    Column {
        id: content
        anchors.left: parent.left
        anchors.right: parent.right
        spacing: 8 * root.s

        PageHead {
            s: root.s
            title: "LECTURE"

            Row {
                visible: root.speaker !== null
                spacing: 5 * root.s
                GlyphIcon {
                    anchors.verticalCenter: parent.verticalCenter
                    width: 12 * root.s
                    height: 12 * root.s
                    name: root.speaker && root.speaker.icon === "audio-card" ? "speaker" : "headphones"
                    color: Theme.subtle
                    stroke: 1.8
                }
                Text {
                    readonly property int pct: Fmt.batteryPct(root.speaker)
                    anchors.verticalCenter: parent.verticalCenter
                    width: Math.min(implicitWidth, 150 * root.s)
                    elide: Text.ElideRight
                    text: root.speaker ? (root.speaker.deviceName || root.speaker.name) + (pct >= 0 ? " · " + pct + " %" : "") : ""
                    color: Theme.subtle
                    font.family: Theme.font
                    font.pixelSize: 10.5 * root.s
                    font.weight: Font.Medium
                }
            }
            Item {
                width: 14 * root.s
                height: 14 * root.s
                GlyphIcon {
                    anchors.fill: parent
                    name: "chevron-down"
                    color: more.containsMouse ? Theme.cream : Theme.subtle
                    stroke: 1.9
                }
                MouseArea {
                    id: more
                    anchors.fill: parent
                    anchors.margins: -6 * root.s
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: root.requestExpand()
                }
                InfoTip { anchors.fill: parent; title: "Garder l'île ouverte"; show: more.containsMouse }
            }
        }

        /** Plusieurs lecteurs : un clic passe à l'autre, celui qu'on quitte se met en pause (sauf s'il est muet). */
        ChipBar {
            id: players
            readonly property var list: Players.pickable
            width: parent.width
            s: root.s
            value: root.player ? root.player.dbusName : ""
            model: list.map(function (p) { return [p.dbusName, Players.labelOf(p)]; })
            onPicked: (name) => {
                for (var i = 0; i < list.length; i++)
                    if (list[i].dbusName === name && list[i] !== root.player) return Players.switchTo(list[i]);
            }
        }

        Case {
            id: now
            width: parent.width
            height: root.coverS + 2 * root.pad + (root.lengthSec > 0 || root.live ? 24 * root.s : 0)
            s: root.s

            // Verre liquide : la pochette floue teinte la case, un voile garde le texte lisible.
            ClippingRectangle {
                id: haze
                anchors.fill: parent
                anchors.margins: 1
                radius: now.radius - 1
                color: "transparent"
                visible: Ui.liquid && root.active && root.everReady
                CrossImage {
                    anchors.fill: parent
                    source: root.everReady ? root.coverSource : ""
                    sourceW: 96
                    sourceH: 96
                    duration: 600
                    opacity: 0.40
                    layer.enabled: haze.visible
                    layer.effect: MultiEffect { blurEnabled: true; blur: 1.0; blurMax: 48; saturation: 0.15 }
                }
                Rectangle {
                    anchors.fill: parent
                    color: Qt.alpha(Theme.cardTop, 0.35)
                }
            }

            Item {
                id: art
                x: root.pad
                y: root.pad
                width: root.coverS
                height: root.coverS

                VinylDisc {
                    visible: root.vinyl
                    width: parent.width
                    art: root.vinyl ? root.coverSource : ""
                    playing: root.playing
                    active: root.active
                }
                ClippingRectangle {
                    visible: !root.vinyl
                    anchors.fill: parent
                    radius: 10 * root.s
                    color: Qt.alpha(Theme.cream, 0.08)
                    CrossImage {
                        anchors.fill: parent
                        source: root.coverSource
                        sourceW: Math.ceil(width * 2)
                        sourceH: Math.ceil(height * 2)
                        onReady: root.everReady = true
                        onFailed: root.everReady = false
                    }
                }
                // Sans pochette : quatre barres qui suivent le vrai son, une note en pause.
                Row {
                    id: eq
                    anchors.centerIn: parent
                    spacing: 3 * root.s
                    visible: !root.everReady && !root.vinyl && root.playing
                    readonly property bool wanted: visible && root.active
                    onWantedChanged: AudioLevel.want("mediaSurface", wanted)
                    Component.onDestruction: AudioLevel.want("mediaSurface", false)
                    Repeater {
                        model: 4
                        Rectangle {
                            required property int index
                            anchors.verticalCenter: parent.verticalCenter
                            width: 3 * root.s
                            height: (4 + 16 * (AudioLevel.levels[index] || 0)) * root.s
                            radius: width / 2
                            color: Theme.vermLit
                            Behavior on height { NumberAnimation { duration: 70 } }
                        }
                    }
                }
                GlyphIcon {
                    anchors.centerIn: parent
                    visible: !root.everReady && !root.vinyl && !root.playing
                    width: 22 * root.s
                    height: 22 * root.s
                    name: "music"
                    color: Theme.subtle
                }
            }

            Column {
                anchors.left: art.right
                anchors.leftMargin: 12 * root.s
                anchors.right: parent.right
                anchors.rightMargin: 13 * root.s
                anchors.verticalCenter: art.verticalCenter
                spacing: 3 * root.s

                Row {
                    visible: root.source.length > 0 && !players.visible
                    spacing: 5 * root.s
                    bottomPadding: 1 * root.s
                    GlyphIcon {
                        anchors.verticalCenter: name.verticalCenter
                        width: 11 * root.s
                        height: 11 * root.s
                        forceMaterial: true
                        name: root.jelly ? "jellyfin" : (Players.brand || "music")
                        color: Theme.subtle
                        stroke: 1.9
                    }
                    Text {
                        id: name
                        text: root.source
                        color: Theme.subtle
                        font.family: Theme.font
                        font.pixelSize: 10 * root.s
                        font.weight: Font.Medium
                    }
                }
                Marquee {
                    width: parent.width
                    text: root.title
                    color: Theme.cream
                    pixelSize: 13 * root.s
                    weight: Font.DemiBold
                    active: root.active
                }
                Marquee {
                    visible: text.length > 0
                    width: parent.width
                    text: root.sub
                    color: Theme.subtle
                    pixelSize: 10.5 * root.s
                    weight: Font.Medium
                    active: root.active
                }
            }

            // ── Temps écoulé, barre (cliquable et glissable), durée ; « Direct » pour un flux sans fin
            Item {
                id: seekRow
                visible: root.lengthSec > 0 || root.live
                anchors.left: parent.left
                anchors.leftMargin: 13 * root.s
                anchors.right: parent.right
                anchors.rightMargin: 13 * root.s
                anchors.bottom: parent.bottom
                anchors.bottomMargin: 9 * root.s
                height: 16 * root.s

                component Clock: Text {
                    visible: !root.live
                    anchors.verticalCenter: parent.verticalCenter
                    color: Theme.subtle
                    font.family: Theme.font
                    font.pixelSize: 10 * root.s
                    font.weight: Font.Medium
                    font.features: { "tnum": 1 }
                }
                Clock {
                    id: at
                    anchors.left: parent.left
                    text: Fmt.fmtDuration(root.dragging ? root.dragFrac * root.lengthSec : root.positionSec)
                }
                Clock {
                    id: len
                    anchors.right: parent.right
                    text: Fmt.fmtDuration(root.lengthSec)
                }

                Row {
                    id: onAir
                    visible: root.live
                    anchors.left: parent.left
                    anchors.verticalCenter: parent.verticalCenter
                    spacing: 6 * root.s
                    Rectangle {
                        id: dot
                        anchors.verticalCenter: parent.verticalCenter
                        width: 7 * root.s
                        height: width
                        radius: width / 2
                        color: Theme.stateBad
                        SequentialAnimation on opacity {
                            running: onAir.visible && root.active && root.playing
                            loops: Animation.Infinite
                            NumberAnimation { from: 1; to: 0.3; duration: Motion.ms(800); easing.type: Easing.InOutSine }
                            NumberAnimation { from: 0.3; to: 1; duration: Motion.ms(800); easing.type: Easing.InOutSine }
                            onRunningChanged: if (!running) dot.opacity = 1
                        }
                    }
                    Text {
                        text: "En direct"
                        color: Theme.cream
                        font.family: Theme.font
                        font.pixelSize: 10.5 * root.s
                        font.weight: Font.Medium
                    }
                }

                Canvas {
                    id: bar
                    visible: !root.live
                    anchors.left: at.right
                    anchors.leftMargin: 8 * root.s
                    anchors.right: len.left
                    anchors.rightMargin: 8 * root.s
                    anchors.verticalCenter: parent.verticalCenter
                    height: 12 * root.s

                    readonly property real inset: 3 * root.s
                    readonly property real usable: Math.max(1, width - 2 * inset)
                    /** Glisse d'un relevé à l'autre (une seconde), sauf quand on saute ailleurs dans la lecture. */
                    property real drawF: root.frac
                    property real lastFrac: 0
                    Behavior on drawF {
                        enabled: Math.abs(root.frac - bar.lastFrac) < 0.02
                        NumberAnimation { duration: 1000 }
                    }
                    readonly property real headX: inset + drawF * usable
                    readonly property int step: Math.round(headX * 2)
                    onStepChanged: requestPaint()
                    onWidthChanged: requestPaint()
                    onVisibleChanged: if (visible) requestPaint()
                    Connections { target: root; function onFracChanged() { Qt.callLater(function () { bar.lastFrac = root.frac; }); } }

                    /** Material : la partie lue ondule et avance, à plat en pause ; verre liquide : trait droit. */
                    readonly property bool wavy: Ui.material
                    property real phase: 0
                    property real amp: root.playing ? 1 : 0
                    Behavior on amp { NumberAnimation { duration: Motion.standard; easing.type: Motion.easeStandard } }
                    onAmpChanged: if (wavy) requestPaint()
                    onWavyChanged: requestPaint()
                    Timer {
                        interval: 40
                        repeat: true
                        running: bar.wavy && bar.visible && root.active && root.playing
                        onTriggered: { bar.phase = (bar.phase + 0.22) % (Math.PI * 2); bar.requestPaint(); }
                    }

                    onPaint: {
                        const ctx = getContext("2d"), cy = height / 2, hx = headX, k = root.s;
                        ctx.reset();
                        if (width <= 0 || height <= 0) return;
                        ctx.lineCap = "round";
                        ctx.lineJoin = "round";
                        const line = (color, w, x0, x1) => { ctx.strokeStyle = color; ctx.lineWidth = w; ctx.beginPath(); ctx.moveTo(x0, cy); ctx.lineTo(x1, cy); ctx.stroke(); };
                        line(Ui.trackColor, 3 * k, Math.min(hx + 3 * k, width - inset), width - inset);
                        if (drawF <= 0.002) return;
                        if (wavy && amp > 0.01) {
                            // L'onde retombe à plat au début et à la tête pour s'y raccorder.
                            const a = 2.3 * k * amp, f = Math.PI * 2 / (15 * k), edge = 9 * k;
                            ctx.strokeStyle = Theme.vermLit;
                            ctx.lineWidth = 3 * k;
                            ctx.beginPath();
                            ctx.moveTo(inset, cy);
                            for (let x = inset; x <= hx; x += 1.5 * k)
                                ctx.lineTo(x, cy + a * Math.min(1, (x - inset) / edge, (hx - x) / edge) * Math.sin(f * (x - inset) - phase));
                            ctx.lineTo(hx, cy);
                            ctx.stroke();
                        } else {
                            line(Theme.vermLit, 3 * k, inset, hx);
                        }
                        ctx.fillStyle = Theme.vermLit;
                        ctx.beginPath();
                        if (wavy) ctx.roundedRect(hx - 1.6 * k, cy - 5 * k, 3.2 * k, 10 * k, 1.6 * k, 1.6 * k);
                        else ctx.arc(hx, cy, 3 * k, 0, Math.PI * 2);
                        ctx.fill();
                    }

                    MouseArea {
                        anchors.fill: parent
                        anchors.margins: -8 * root.s
                        enabled: !root.jelly && !root.live && root.has && root.player.canSeek && root.player.positionSupported && root.lengthSec > 0
                        cursorShape: Qt.PointingHandCursor
                        function fracAt(x) { return Math.max(0, Math.min(1, (x - 8 * root.s - bar.inset) / bar.usable)); }
                        onPressed: (e) => { root.dragFrac = fracAt(e.x); root.dragging = true; }
                        onPositionChanged: (e) => root.dragFrac = fracAt(e.x)
                        onReleased: { Players.seekTo(root.dragFrac); root.dragging = false; }
                        onCanceled: root.dragging = false
                    }
                }
            }
        }

        Row {
            id: buttons
            readonly property int count: root.loopOk ? 5 : 4
            width: parent.width
            spacing: 6 * root.s

            Command {
                icon: "prev"
                can: root.jelly || (root.has && root.player.canGoPrevious)
                onClicked: root.jelly ? JellyNow.prev() : root.player.previous()
            }
            Command {
                icon: root.playing ? "pause" : "play"
                lit: root.playing
                can: root.jelly || (root.has && root.player.canTogglePlaying)
                onClicked: root.jelly ? JellyNow.toggle() : root.player.togglePlaying()
            }
            Command {
                icon: "next"
                can: root.jelly || (root.has && root.player.canGoNext)
                onClicked: root.jelly ? JellyNow.next() : root.player.next()
            }
            Command {
                icon: "stop"
                can: root.jelly || (root.has && root.player.canControl)
                onClicked: root.jelly ? JellyNow.stop() : root.player.stop()
            }
            /** Répéter : non, le morceau (1), toute la liste. */
            Command {
                visible: root.loopOk
                icon: "repeat"
                lit: root.loopState !== MprisLoopState.None
                badge: root.loopState === MprisLoopState.Track ? "1" : ""
                onClicked: root.player.loopState = root.loopState === MprisLoopState.None ? MprisLoopState.Track
                    : root.loopState === MprisLoopState.Track ? MprisLoopState.Playlist : MprisLoopState.None
            }
        }
    }
}
