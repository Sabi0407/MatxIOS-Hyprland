import QtQuick
import QtQuick.Effects
import "../Singletons"

/**
 * Dynamic V2 — carte affichée au survol de l'île (étape intermédiaire : petite carte au survol, centre de contrôle au clic).
 * Gauche : pochette, titre, artiste et commandes (précédent, lecture / pause, suivant).
 * Bas : météo discrète à gauche, espaces de travail au-dessus de la date (à droite).
 * Sans lecture, pas de partie gauche : la carte se resserre (Pill.hoverW) et la météo passe au centre, en bas.
 * Droite : la semaine autour d'aujourd'hui (l'heure elle-même est dessinée par Pill.v2Clock, qui glisse vers le centre
 * de contrôle). Un clic ailleurs que sur un bouton ouvre le centre de contrôle.
 */
Item {
    id: dh

    property real s: 1
    property bool live: false
    /** Teinte du bras et de l'anneau du vinyle (celle du média, fournie par Pill). */
    property color tint: Theme.vermLit
    property string date: ""
    property string screenName: ""
    /** Maintenant (SystemClock de Pill) : la bande de la semaine se recalcule à chaque minute. */
    property var now: new Date()
    /** Hauteur occupée par l'heure (en haut à droite), fournie par Pill pour placer la semaine juste dessous. */
    property real clockH: 38 * s
    /** Largeur du bloc de droite (heure + semaine) : Pill centre l'heure dessus. */
    property real rightW: 210 * s
    /** Événements restants aujourd'hui (Events.upcoming) et hauteur de la bande qui les montre, 0 s'il n'y en a pas. */
    property var events: []
    property real eventH: 0
    /** Hauteur des lignes « micro / webcam actif · appli » tout en bas (0 : rien d'utilisé). */
    property real privacyH: 0
    readonly property var nextEvent: events.length > 0 ? events[0] : null
    signal openControl()
    /** Clic sur la lecture en cours : carte média (précédent, lecture / pause, suivant, arrêt). */
    signal openMedia()
    /** Clic sur la météo : carte météo, comme dans Bubble. */
    signal openWeather()
    /** Clic sur la bande des jours : calendrier, comme un clic sur l'heure. */
    signal openCalendar()
    /** Les espaces de travail de la carte. */
    property alias wsRef: ws

    readonly property bool jelly: !Players.has && JellyNow.active
    readonly property bool hasMedia: Players.has || JellyNow.active
    readonly property string mTitle: Players.has ? Players.shownTitle : (JellyNow.active ? JellyNow.title : "")
    readonly property string mArtist: Players.has ? Players.artist : (JellyNow.active ? JellyNow.sub : "")
    readonly property string mArt: Players.has ? Players.artUrl : (JellyNow.active ? JellyNow.art : "")
    readonly property bool playing: Players.has ? Players.playing : (JellyNow.active && !JellyNow.paused)
    /** Spotify : la pochette devient un vinyle qui tourne, avec son bras de lecture. */
    readonly property bool vinyl: !jelly && Players.has && Players.brand === "spotify" && art.status === Image.Ready
    readonly property bool canPrev: jelly || (Players.has && Players.active.canGoPrevious)
    readonly property bool canNext: jelly || (Players.has && Players.active.canGoNext)
    readonly property bool canPlay: jelly || (Players.has && Players.active.canTogglePlaying)

    /** Sept jours centrés sur aujourd'hui (les deux bouts s'estompent) : { n: jour du mois, w: jour de la semaine, off: écart }. */
    readonly property var days: {
        var base = new Date(now.getFullYear(), now.getMonth(), now.getDate());
        var out = [];
        for (var i = -3; i <= 3; i++) {
            var d = new Date(base.getFullYear(), base.getMonth(), base.getDate() + i);
            out.push({ n: d.getDate(), w: d.getDay(), off: i });
        }
        return out;
    }
    readonly property var letters: ["D", "L", "M", "M", "J", "V", "S"]
    readonly property var abbrs: ["DIM", "LUN", "MAR", "MER", "JEU", "VEN", "SAM"]

    MouseArea {
        anchors.fill: parent
        enabled: dh.live
        cursorShape: Qt.PointingHandCursor
        onClicked: dh.openControl()
    }

    // ── Gauche : lecture en cours (pochette, titre, artiste, commandes)
    Item {
        id: mediaBlock
        visible: dh.hasMedia
        anchors.left: parent.left
        anchors.leftMargin: 20 * dh.s
        anchors.top: parent.top
        anchors.topMargin: 14 * dh.s
        /** Côté de la pochette ou de la plaquette du vinyle : celle-ci remplit toute la hauteur de la carte (14 px de marge en haut et en bas). */
        readonly property real slot: 114 * dh.s
        width: slot + 12 * dh.s + 150 * dh.s
        height: slot

        VinylDisc {
            id: vinylDisc
            visible: dh.vinyl
            width: mediaBlock.slot
            art: dh.mArt
            playing: dh.playing
            active: dh.live
            tint: dh.tint
        }

        // Ombre portée de la pochette
        Rectangle {
            visible: cover.visible
            x: 0; y: 3 * dh.s
            width: cover.width; height: cover.height
            radius: cover.radius
            color: Qt.alpha("black", 0.5)
            layer.enabled: visible
            layer.effect: MultiEffect { blurEnabled: true; blur: 0.5; blurMax: 14 }
        }
        Rectangle {
            id: cover
            visible: dh.hasMedia && !dh.vinyl
            width: mediaBlock.slot; height: width
            radius: 18 * dh.s
            color: Qt.rgba(1, 1, 1, 0.06)
            clip: true
            border.width: 1
            border.color: Qt.alpha("white", 0.10)
            // En pause, la pochette se retire un peu : l'état se lit d'un coup d'œil
            scale: dh.playing ? 1 : 0.965
            Behavior on scale { NumberAnimation { duration: Motion.ms(320); easing.type: Easing.OutCubic } }
            Image {
                id: art
                anchors.fill: parent
                source: dh.mArt
                fillMode: Image.PreserveAspectCrop
                asynchronous: true
                sourceSize: Qt.size(320, 320)
                visible: dh.hasMedia && status === Image.Ready
            }
            Text {
                anchors.centerIn: parent
                visible: !art.visible
                text: "♪"
                color: Theme.vermLit
                font.family: Theme.font
                font.pixelSize: 30 * dh.s
            }
            // Voile bas : rend l'étiquette de la source et l'égaliseur lisibles sur n'importe quelle pochette
            Rectangle {
                anchors.left: parent.left; anchors.right: parent.right; anchors.bottom: parent.bottom
                height: parent.height * 0.42
                gradient: Gradient {
                    GradientStop { position: 0.0; color: "transparent" }
                    GradientStop { position: 1.0; color: Qt.alpha("black", 0.62) }
                }
            }
            // Pause : voile léger sur toute la pochette
            Rectangle {
                anchors.fill: parent
                color: Qt.alpha("black", 0.28)
                opacity: dh.playing ? 0 : 1
                Behavior on opacity { NumberAnimation { duration: Motion.ms(320) } }
            }
            // Source (YouTube, Mpv, Firefox…)
            Rectangle {
                visible: srcLabel.text.length > 0
                anchors.left: parent.left; anchors.bottom: parent.bottom
                anchors.leftMargin: 8 * dh.s; anchors.bottomMargin: 8 * dh.s
                width: srcLabel.implicitWidth + 12 * dh.s
                height: 16 * dh.s
                radius: height / 2
                color: Qt.alpha("black", 0.45)
                border.width: 1
                border.color: Qt.alpha("white", 0.14)
                Text {
                    id: srcLabel
                    anchors.centerIn: parent
                    text: dh.jelly ? "Jellyfin" : Players.serviceLabel.length > 0 ? Players.serviceLabel : (Players.has ? Players.labelOf(Players.active) : "")
                    color: Theme.cream
                    font.family: Theme.font
                    font.pixelSize: 8.5 * dh.s
                    font.weight: Font.Bold
                    font.letterSpacing: 0.4
                }
            }
            // Égaliseur : quatre barres qui dansent en lecture
            Row {
                anchors.right: parent.right; anchors.bottom: parent.bottom
                anchors.rightMargin: 9 * dh.s; anchors.bottomMargin: 9 * dh.s
                spacing: 2 * dh.s
                opacity: dh.playing ? 1 : 0.35
                Behavior on opacity { NumberAnimation { duration: Motion.ms(250) } }
                Repeater {
                    model: 4
                    delegate: Rectangle {
                        id: bar
                        required property int index
                        width: 2.5 * dh.s
                        height: 4 * dh.s
                        anchors.bottom: parent.bottom
                        radius: width / 2
                        color: dh.tint
                        SequentialAnimation on height {
                            running: dh.playing && dh.live
                            loops: Animation.Infinite
                            NumberAnimation { to: (7 + (bar.index * 3) % 6) * dh.s; duration: 280 + bar.index * 90; easing.type: Easing.InOutSine }
                            NumberAnimation { to: 3 * dh.s; duration: 320 + bar.index * 70; easing.type: Easing.InOutSine }
                        }
                    }
                }
            }
        }

        MouseArea {
            width: mediaBlock.slot; height: width
            enabled: dh.live && dh.hasMedia
            cursorShape: Qt.PointingHandCursor
            onClicked: dh.openMedia()
        }

        Column {
            x: mediaBlock.slot + 14 * dh.s
            anchors.verticalCenter: parent.verticalCenter
            width: 150 * dh.s
            spacing: 3 * dh.s

            Text {
                width: parent.width
                elide: Text.ElideRight
                maximumLineCount: 1
                wrapMode: Text.NoWrap
                textFormat: Text.PlainText
                visible: dh.hasMedia
                text: dh.mTitle
                color: Theme.cream
                font.family: Theme.font
                font.pixelSize: 13 * dh.s
                font.weight: Font.Bold
                MouseArea {
                    anchors.fill: parent
                    enabled: dh.live && dh.hasMedia
                    cursorShape: Qt.PointingHandCursor
                    onClicked: dh.openMedia()
                }
            }
            Text {
                width: parent.width
                visible: text.length > 0
                elide: Text.ElideRight
                maximumLineCount: 1
                wrapMode: Text.NoWrap
                textFormat: Text.PlainText
                text: dh.hasMedia ? dh.mArtist : ""
                color: Theme.dim
                font.family: Theme.font
                font.pixelSize: 10.5 * dh.s
            }

            Row {
                visible: dh.hasMedia
                spacing: 6 * dh.s
                topPadding: 4 * dh.s

                Repeater {
                    model: [
                        { icon: "prev", can: dh.canPrev, act: 0 },
                        { icon: dh.playing ? "pause" : "play", can: dh.canPlay, act: 1 },
                        { icon: "next", can: dh.canNext, act: 2 }
                    ]
                    delegate: Item {
                        id: btn
                        required property var modelData
                        width: 26 * dh.s; height: 26 * dh.s
                        opacity: modelData.can ? 1 : 0.35
                        Rectangle {
                            anchors.fill: parent
                            radius: width / 2
                            color: Qt.rgba(1, 1, 1, btnArea.pressed ? 0.16 : (btnArea.containsMouse && btn.modelData.can ? 0.10 : 0))
                            Behavior on color { ColorAnimation { duration: Motion.fast } }
                        }
                        GlyphIcon {
                            anchors.centerIn: parent
                            width: 13 * dh.s; height: width
                            name: btn.modelData.icon
                            color: Theme.cream
                        }
                        MouseArea {
                            id: btnArea
                            anchors.fill: parent
                            hoverEnabled: true
                            enabled: dh.live && btn.modelData.can
                            cursorShape: Qt.PointingHandCursor
                            onClicked: {
                                var a = btn.modelData.act;
                                if (dh.jelly) {
                                    if (a === 0) JellyNow.prev(); else if (a === 1) JellyNow.toggle(); else JellyNow.next();
                                } else if (Players.has) {
                                    if (a === 0) Players.active.previous(); else if (a === 1) Players.active.togglePlaying(); else Players.active.next();
                                }
                            }
                        }
                    }
                }
            }

            // Progression : temps écoulé, barre cliquable (déplacement dans la lecture), durée ; « EN DIRECT » pour un flux sans fin.
            // Absente pour Spotify (vinyle). Jellyfin : affichage seul, le serveur ne permet pas de se déplacer dans la lecture.
            Item {
                id: progress
                visible: dh.hasMedia && !dh.vinyl
                width: parent.width
                height: visible ? 16 * dh.s : 0
                readonly property real pos: dh.jelly ? JellyNow.livePos : Players.livePos
                readonly property real len: dh.jelly ? JellyNow.len : Players.lengthSec
                readonly property bool stream: !dh.jelly && Players.live
                // Position affichée : la position réelle (relevée chaque seconde) prolongée en continu entre deux relevés, pour que le
                // curseur glisse au lieu de sauter d'une seconde à la fois ; chaque relevé la recale (seek, changement de morceau).
                property real base: pos
                property double stampMs: Date.now()
                property double nowMs: Date.now()
                onPosChanged: { base = pos; stampMs = Date.now(); nowMs = stampMs; }
                onVisibleChanged: if (visible) { base = pos; stampMs = Date.now(); nowMs = stampMs; }
                readonly property real shown: {
                    var v = base + ((dh.playing && !stream) ? Math.max(0, nowMs - stampMs) / 1000 : 0);
                    return len > 0 ? Math.max(0, Math.min(len, v)) : Math.max(0, v);
                }
                Timer {
                    interval: 80
                    repeat: true
                    running: progress.visible && dh.live && dh.playing && !progress.stream
                    onTriggered: progress.nowMs = Date.now()
                }
                readonly property real frac: len > 0 ? Math.max(0, Math.min(1, shown / len)) : 0
                function fmt(t) {
                    t = Math.max(0, Math.floor(t));
                    var h = Math.floor(t / 3600), m = Math.floor((t % 3600) / 60), sec = t % 60;
                    return (h > 0 ? h + ":" + (m < 10 ? "0" : "") : "") + m + ":" + (sec < 10 ? "0" : "") + sec;
                }
                Text {
                    id: tPos
                    anchors.left: parent.left
                    anchors.verticalCenter: parent.verticalCenter
                    visible: !progress.stream
                    text: progress.fmt(progress.shown)
                    color: Theme.dim
                    font.family: Theme.font
                    font.pixelSize: 9 * dh.s
                }
                Text {
                    id: tLen
                    anchors.right: parent.right
                    anchors.verticalCenter: parent.verticalCenter
                    visible: !progress.stream
                    text: progress.fmt(progress.len)
                    color: Theme.dim
                    font.family: Theme.font
                    font.pixelSize: 9 * dh.s
                }
                Rectangle {
                    id: track
                    visible: !progress.stream
                    anchors.left: tPos.right; anchors.right: tLen.left
                    anchors.leftMargin: 6 * dh.s; anchors.rightMargin: 6 * dh.s
                    anchors.verticalCenter: parent.verticalCenter
                    height: seekArea.containsMouse ? 5 * dh.s : 3 * dh.s
                    radius: height / 2
                    // Material + « Progression ondulée » : la barre droite s'efface, l'onde ci-dessous la remplace.
                    color: Ui.waveBar ? "transparent" : Qt.rgba(1, 1, 1, 0.14)
                    Behavior on height { NumberAnimation { duration: Motion.fast } }
                    Rectangle {
                        visible: !Ui.waveBar
                        width: parent.width * progress.frac
                        height: parent.height
                        radius: parent.radius
                        color: dh.tint
                    }
                    WavyBar {
                        visible: Ui.waveBar
                        anchors.verticalCenter: parent.verticalCenter
                        width: parent.width
                        height: implicitHeight
                        s: dh.s
                        value: progress.frac
                        fill: dh.tint
                        track: Qt.rgba(1, 1, 1, 0.14)
                        flowing: dh.playing
                        animated: dh.live && !Flags.reduceMotion
                    }
                    Rectangle {
                        visible: seekArea.containsMouse
                        x: parent.width * progress.frac - width / 2
                        anchors.verticalCenter: parent.verticalCenter
                        width: 9 * dh.s; height: width; radius: width / 2
                        color: Theme.cream
                    }
                    MouseArea {
                        id: seekArea
                        anchors.fill: parent
                        anchors.topMargin: -7 * dh.s; anchors.bottomMargin: -7 * dh.s
                        hoverEnabled: true
                        enabled: dh.live && !dh.jelly && Players.has && Players.active.canSeek
                        cursorShape: Qt.PointingHandCursor
                        onClicked: (m) => Players.seekTo(m.x / width)
                    }
                }
                // Flux sans fin
                Row {
                    visible: progress.stream
                    anchors.verticalCenter: parent.verticalCenter
                    spacing: 5 * dh.s
                    Rectangle { width: 6 * dh.s; height: width; radius: width / 2; color: "#ff4d4d"; anchors.verticalCenter: parent.verticalCenter }
                    Text {
                        text: "EN DIRECT"
                        color: Theme.dim
                        font.family: Theme.font
                        font.pixelSize: 9 * dh.s
                        font.weight: Font.Bold
                        font.letterSpacing: 0.6
                    }
                }
            }
        }
    }

    // ── Bas : météo discrète à gauche (un clic ouvre la carte météo), espaces de travail au-dessus de la date (à droite)
    Item {
        id: wxGlance
        visible: Weather.ready
        anchors.left: parent.left
        // Sans lecture : la carte est étroite, la météo se centre sous la semaine.
        anchors.leftMargin: dh.hasMedia ? 148 * dh.s : (parent.width - width) / 2
        anchors.bottom: parent.bottom
        anchors.bottomMargin: (dh.hasMedia ? 11 : 5) * dh.s + dh.eventH + dh.privacyH
        width: wxRow.implicitWidth
        height: wxRow.implicitHeight
        Row {
            id: wxRow
            spacing: 4 * dh.s
            scale: wxArea.containsMouse ? 1.05 : 1
            transformOrigin: Item.Left
            Behavior on scale { NumberAnimation { duration: Motion.fast; easing.type: Motion.easeStandard } }
            WeatherIcon {
                anchors.verticalCenter: parent.verticalCenter
                width: 12 * dh.s; height: width
                name: Weather.glyphFor(Weather.codeNow, Weather.isDay)
                color: wxArea.containsMouse ? Theme.cream : Theme.faint
                stroke: 1.8
                live: dh.live
            }
            Text {
                anchors.verticalCenter: parent.verticalCenter
                text: Weather.tempText(Weather.tempNow)
                color: wxArea.containsMouse ? Theme.cream : Theme.faint
                font.family: Theme.font
                font.pixelSize: 10.5 * dh.s
                font.weight: Font.Medium
                font.features: { "tnum": 1 }
            }
        }
        MouseArea {
            id: wxArea
            anchors.centerIn: parent
            width: wxRow.implicitWidth + 14 * dh.s
            height: wxRow.implicitHeight + 10 * dh.s
            hoverEnabled: true
            enabled: dh.live
            cursorShape: Qt.PointingHandCursor
            onClicked: dh.openWeather()
        }
    }

    Item {
        x: parent.width - 22 * dh.s - dh.rightW / 2 - width / 2
        y: 14 * dh.s + dh.clockH + 5 * dh.s
        width: ws.implicitWidth
        height: ws.implicitHeight
        Workspaces {
            id: ws
            width: implicitWidth
            screenName: dh.screenName
            s: dh.s * 0.8
            enabled: dh.live
        }
    }

    // ── Tout en bas : le cours en cours ou le prochain d'aujourd'hui ; un clic ouvre le calendrier
    Rectangle {
        id: eventStrip
        visible: dh.eventH > 0 && dh.nextEvent !== null
        anchors.left: parent.left; anchors.right: parent.right; anchors.bottom: parent.bottom
        anchors.leftMargin: 14 * dh.s; anchors.rightMargin: 14 * dh.s; anchors.bottomMargin: 8 * dh.s + dh.privacyH
        height: 34 * dh.s
        radius: 10 * dh.s
        color: Qt.alpha(Theme.cream, eventArea.containsMouse ? 0.12 : 0.07)

        Rectangle {
            id: eventMark
            anchors.left: parent.left; anchors.leftMargin: 8 * dh.s
            anchors.verticalCenter: parent.verticalCenter
            width: 3 * dh.s; height: parent.height - 14 * dh.s; radius: width / 2
            color: dh.nextEvent && dh.nextEvent.color ? dh.nextEvent.color : Theme.vermLit
        }
        Column {
            anchors.left: eventMark.right; anchors.leftMargin: 8 * dh.s
            anchors.right: parent.right; anchors.rightMargin: 8 * dh.s
            anchors.verticalCenter: parent.verticalCenter
            spacing: 1 * dh.s
            Text {
                width: parent.width; elide: Text.ElideRight
                textFormat: Text.PlainText
                text: dh.nextEvent ? dh.nextEvent.text : ""
                color: Theme.cream
                font.family: Theme.font; font.pixelSize: 10.5 * dh.s; font.weight: Font.DemiBold
            }
            Text {
                width: parent.width; elide: Text.ElideRight
                textFormat: Text.PlainText
                text: {
                    var e = dh.nextEvent;
                    if (!e) return "";
                    var h = Qt.formatTime(dh.now, "HH:mm");
                    var when = !e.time ? "Toute la journée"
                        : (e.time <= h && e.endTime ? "En cours · jusqu'à " + e.endTime : e.time + (e.endTime ? " – " + e.endTime : ""));
                    return when + (dh.events.length > 1 ? "  ·  +" + (dh.events.length - 1) : "");
                }
                color: Theme.dim
                font.family: Theme.font; font.pixelSize: 9.5 * dh.s
                font.features: { "tnum": 1 }
            }
        }
        MouseArea {
            id: eventArea
            anchors.fill: parent
            hoverEnabled: true
            enabled: dh.live
            cursorShape: Qt.PointingHandCursor
            onClicked: dh.openCalendar()
        }
    }

    // ── Micro / webcam utilisés : « actif · appli »
    PrivacyLines {
        visible: dh.privacyH > 0
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.bottom: parent.bottom
        anchors.bottomMargin: 6 * dh.s
        s: dh.s
        live: dh.live
        maxW: dh.width - 48 * dh.s
    }

    // ── Droite : la semaine autour d'aujourd'hui, sous l'heure (dessinée par Pill.v2Clock)
    Row {
        id: weekBlock
        anchors.right: parent.right
        anchors.rightMargin: 22 * dh.s
        anchors.top: parent.top
        anchors.topMargin: 14 * dh.s + dh.clockH + 26 * dh.s
        width: dh.rightW

        Repeater {
            model: dh.days
            delegate: Item {
                id: dayCell
                required property var modelData
                readonly property bool today: modelData.off === 0
                readonly property bool weekend: modelData.w === 0 || modelData.w === 6
                width: dh.rightW / 7
                height: 40 * dh.s
                opacity: Math.abs(modelData.off) === 3 ? 0.35 : 1

                Rectangle {
                    visible: dayCell.today
                    anchors.fill: parent
                    anchors.leftMargin: 1 * dh.s
                    anchors.rightMargin: 1 * dh.s
                    radius: 9 * dh.s
                    color: Qt.alpha(Theme.cream, 0.10)
                }
                Column {
                    anchors.centerIn: parent
                    spacing: 3 * dh.s
                    Text {
                        anchors.horizontalCenter: parent.horizontalCenter
                        text: dayCell.today ? dh.abbrs[dayCell.modelData.w] : dh.letters[dayCell.modelData.w]
                        color: dayCell.today ? Theme.cream : (dayCell.weekend ? Qt.alpha(Theme.stateBad, 0.8) : Theme.faint)
                        font.family: Theme.font
                        font.pixelSize: 9.5 * dh.s
                        font.weight: dayCell.today ? Font.Bold : Font.Medium
                    }
                    Text {
                        anchors.horizontalCenter: parent.horizontalCenter
                        text: dayCell.modelData.n
                        color: dayCell.today ? Theme.vermLit : (dayCell.weekend ? Theme.stateBad : Theme.subtle)
                        font.family: Theme.font
                        font.pixelSize: (dayCell.today ? 14 : 12) * dh.s
                        font.weight: dayCell.today ? Font.Bold : Font.Medium
                        font.features: { "tnum": 1 }
                    }
                }
            }
        }
    }

    MouseArea {
        anchors.fill: weekBlock
        anchors.margins: -4 * dh.s
        enabled: dh.live
        cursorShape: Qt.PointingHandCursor
        onClicked: dh.openCalendar()
    }
}
