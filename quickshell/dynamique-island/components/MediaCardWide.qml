import QtQuick
import QtQuick.Effects
import Quickshell
import Quickshell.Services.Mpris
import "../Singletons"

/** Carte média « large » façon Material 3 : fond teinté par la pochette, pochette carrée arrondie, titre / artiste /
 *  temps, précédent · barre de lecture · suivant, et un gros bouton lecture-pause rond à droite. Utilisée dans la carte média
 *  de l'île, pour un média Jellyfin seul (sans MPRIS). */
Rectangle {
    id: wide
    /** L'île (Pill) : donnée par chaque utilisation (host: pill). */
    property var host: null
    readonly property var mp: Players.active
    /** Aucun lecteur MPRIS : la lecture Jellyfin vue par le serveur (affichage seul, sans commandes). */
    readonly property bool jelly: !host.hasMedia && JellyNow.active
    readonly property real pos: jelly ? JellyNow.livePos : Players.livePos
    readonly property real len: jelly ? JellyNow.len : Players.lengthSec
    readonly property bool isPlaying: jelly ? !JellyNow.paused : Players.playing
    /** Spotify : pochette en étiquette d'un vinyle qui tourne (comme la carte de la bulle média). */
    readonly property bool vinyl: !jelly && Players.brand === "spotify" && wArtImg.status === Image.Ready
    readonly property bool hasPlaylist: mp && (mp.canGoNext || mp.canGoPrevious)
    readonly property real pad: Math.max(10, Math.min(16, height * 0.1)) * host.s
    /** Pochette : au plus le tiers de la largeur (carte étroite = texte lisible) ; le bloc est centré à la verticale. */
    readonly property real artSize: Math.max(40 * host.s, Math.min(height - 2 * pad, width * 0.26))
    readonly property real vpad: (height - artSize) / 2
    readonly property real frac: wide.len > 0 ? Math.max(0, Math.min(1, wide.pos / wide.len)) : 0
    readonly property bool seekable: !jelly && wide.len > 0 && mp && mp.canSeek
    readonly property color tint: host.mediaTint
    radius: Ui.shape(22) * host.s
    clip: true
    border.width: Ui.liquid ? 1 : 0
    border.color: Ui.tileEdge
    gradient: Gradient {
        orientation: Gradient.Horizontal
        // Même teinte neutre que la piste des curseurs (crème à 14 %), avec un soupçon d'accent.
        GradientStop { position: 0.0; color: Qt.tint(Qt.alpha(Theme.cream, 0.14), Qt.alpha(wide.tint, 0.05)) }
        GradientStop { position: 1.0; color: Qt.tint(Qt.alpha(Theme.cream, 0.14), Qt.alpha(wide.tint, 0.13)) }
    }

    /** Compteur qui force le recalcul de l'heure de fin (en pause, la position ne bouge plus mais l'heure, si). */
    property int tick: 0
    Timer { interval: 30000; running: wide.visible; repeat: true; onTriggered: wide.tick++ }
    /** « Reste 19 min · fin 03:12 » : minutes restantes et heure d'arrivée si la lecture continue maintenant. */
    property bool remainMinutes: true
    function remainText(rem) {
        var m = Math.max(0, Math.ceil(rem / 60));
        var e = new Date(Date.now() + Math.max(0, rem) * 1000);
        var end = "fin " + ("0" + e.getHours()).slice(-2) + ":" + ("0" + e.getMinutes()).slice(-2);
        return wide.remainMinutes ? "Reste " + m + " min · " + end : end;
    }

    function fmt(sec) {
        var s = Math.max(0, Math.round(sec)), h = Math.floor(s / 3600), m = Math.floor((s % 3600) / 60), r = s % 60;
        return h > 0 ? h + ":" + (m < 10 ? "0" + m : m) + ":" + (r < 10 ? "0" + r : r) : m + ":" + (r < 10 ? "0" + r : r);
    }

    // Clic sur la carte : relève la fenêtre du lecteur (sous les boutons grâce à l'ordre de déclaration).
    MouseArea {
        anchors.fill: parent
        enabled: wide.mp && wide.mp.canRaise
        cursorShape: Qt.PointingHandCursor
        onClicked: wide.mp.raise()
    }

    // Pochette carrée arrondie
    Item {
        id: wArt
        x: wide.pad
        y: wide.vpad
        width: wide.artSize
        height: wide.artSize
        Image {
            id: wArtImg
            anchors.fill: parent
            source: (wide.jelly ? JellyNow.art : Players.artUrl)
            fillMode: Image.PreserveAspectCrop
            asynchronous: true
            sourceSize: Qt.size(Math.ceil(width * 1.5), Math.ceil(height * 1.5))
            visible: false
        }
        Item {
            id: wArtMask
            anchors.fill: parent
            layer.enabled: true
            visible: false
            Rectangle { anchors.fill: parent; radius: Ui.shape(16) * host.s; color: "black" }
        }
        MultiEffect {
            anchors.fill: parent
            source: wArtImg
            visible: wArtImg.status === Image.Ready && !wide.vinyl
            maskEnabled: true
            maskSource: wArtMask
            maskThresholdMin: 0.5
            maskSpreadAtMin: 1.0
        }
        // Sans pochette : l'icône de l'appli sur une pastille teintée
        Rectangle {
            anchors.fill: parent
            visible: wArtImg.status !== Image.Ready && !wide.vinyl
            radius: Ui.shape(16) * host.s
            color: Qt.alpha(wide.tint, 0.25)
            Image {
                anchors.centerIn: parent
                width: parent.width * 0.5
                height: width
                source: Players.appIconFor(Players.active)
                fillMode: Image.PreserveAspectFit
                asynchronous: true
            }
        }
        // Vinyle (Spotify) : sillons, pochette ronde en étiquette, tourne en lecture, reflet fixe.
        Item {
            id: wVinyl
            anchors.fill: parent
            visible: wide.vinyl
            Item {
                id: wDisc
                anchors.fill: parent
                Canvas {
                    anchors.fill: parent
                    onWidthChanged: requestPaint()
                    onPaint: {
                        var ctx = getContext("2d"), c = width / 2;
                        ctx.reset();
                        ctx.fillStyle = "#0d0d0f";
                        ctx.beginPath(); ctx.arc(c, c, c, 0, 2 * Math.PI); ctx.fill();
                        for (var r = c * 0.98; r > c * 0.42; r -= 1.6) {
                            ctx.strokeStyle = (Math.round(r) % 2) ? "rgba(255,255,255,0.045)" : "rgba(0,0,0,0.35)";
                            ctx.lineWidth = 0.8;
                            ctx.beginPath(); ctx.arc(c, c, r, 0, 2 * Math.PI); ctx.stroke();
                        }
                        ctx.strokeStyle = "rgba(255,255,255,0.10)";
                        ctx.lineWidth = 1.2;
                        ctx.beginPath(); ctx.arc(c, c, c - 0.8, 0, 2 * Math.PI); ctx.stroke();
                    }
                }
                Image {
                    id: wLabelImg
                    anchors.centerIn: parent
                    width: parent.width * 0.42
                    height: width
                    source: wide.vinyl ? Players.artUrl : ""
                    fillMode: Image.PreserveAspectCrop
                    asynchronous: true
                    sourceSize: Qt.size(160, 160)
                    visible: false
                }
                Item {
                    id: wLabelMask
                    anchors.fill: wLabelImg
                    layer.enabled: true
                    visible: false
                    Rectangle { anchors.fill: parent; radius: width / 2; color: "black" }
                }
                MultiEffect {
                    anchors.fill: wLabelImg
                    source: wLabelImg
                    maskEnabled: true
                    maskSource: wLabelMask
                    maskThresholdMin: 0.5
                    maskSpreadAtMin: 1.0
                }
                Rectangle {
                    anchors.centerIn: parent
                    width: parent.width * 0.44
                    height: width
                    radius: width / 2
                    color: "transparent"
                    border.width: 1
                    border.color: Qt.alpha(wide.tint, 0.55)
                }
                Rectangle {
                    anchors.centerIn: parent
                    width: 6 * host.s
                    height: width
                    radius: width / 2
                    color: "#0d0d0f"
                    border.width: 1
                    border.color: Qt.alpha("white", 0.25)
                }
                RotationAnimation on rotation {
                    running: wide.vinyl && wide.visible
                    paused: running && !wide.isPlaying
                    from: 0
                    to: 360
                    duration: Motion.ms(4000)
                    loops: Animation.Infinite
                }
            }
            Canvas {
                anchors.fill: parent
                onWidthChanged: requestPaint()
                onPaint: {
                    var ctx = getContext("2d"), c = width / 2;
                    ctx.reset();
                    var g = ctx.createLinearGradient(0, 0, width, height);
                    g.addColorStop(0.0, "rgba(255,255,255,0.16)");
                    g.addColorStop(0.35, "rgba(255,255,255,0.0)");
                    g.addColorStop(0.65, "rgba(255,255,255,0.0)");
                    g.addColorStop(1.0, "rgba(255,255,255,0.07)");
                    ctx.fillStyle = g;
                    ctx.beginPath(); ctx.arc(c, c, c, 0, 2 * Math.PI); ctx.fill();
                }
            }
        }
    }

    // Bouton lecture / pause, rond, à droite
    Rectangle {
        id: wPlay
        readonly property real d: Math.max(36 * host.s, Math.min(58 * host.s, Math.min(wide.height * 0.36, wide.width * 0.14)))
        anchors.right: parent.right
        anchors.rightMargin: wide.pad
        anchors.verticalCenter: parent.verticalCenter
        width: d
        height: d
        radius: d / 2
        color: Qt.alpha(Theme.cream, wPlayArea.containsMouse ? 0.26 : 0.18)
        scale: wPlayArea.pressed ? 0.92 : 1
        Behavior on color { ColorAnimation { duration: Motion.fast } }
        Behavior on scale { NumberAnimation { duration: Math.round(90 * Motion.mult) } }
        GlyphIcon {
            anchors.centerIn: parent
            width: parent.d * 0.42
            height: width
            name: wide.isPlaying ? "pause" : "play"
            color: Theme.cream
        }
        MouseArea {
            id: wPlayArea
            anchors.fill: parent
            hoverEnabled: true
            enabled: wide.jelly || (wide.mp && wide.mp.canTogglePlaying)
            cursorShape: Qt.PointingHandCursor
            onClicked: { if (wide.jelly) JellyNow.toggle(); else wide.mp.togglePlaying(); }
        }
    }

    // Plusieurs médias en cours : sélecteur en haut à droite (au-dessus du bouton lecture)
    MediaSwitch {
        id: wSwitch
        s: host.s
        allowed: wide.height >= 110 * host.s
        anchors.right: parent.right
        anchors.rightMargin: wide.pad
        anchors.top: parent.top
        anchors.topMargin: wide.pad * 0.6
    }

    // Titre, artiste, temps
    Column {
        id: wText
        anchors.left: wArt.right
        anchors.leftMargin: 10 * host.s
        anchors.right: wPlay.left
        anchors.rightMargin: 6 * host.s
        anchors.top: parent.top
        anchors.topMargin: wide.vpad
        spacing: 2 * host.s
        Text {
            width: parent.width - (wSwitch.visible ? Math.max(0, wSwitch.width - wPlay.width - 6 * host.s) : 0)
            text: (wide.jelly ? JellyNow.title : Players.shownTitle)
            elide: Text.ElideRight
            color: Theme.cream
            font.family: Theme.font
            font.pixelSize: Math.max(12, Math.min(16, wide.height * 0.1)) * host.s
            font.weight: Font.DemiBold
        }
        Text {
            width: parent.width
            visible: text.length > 0
            text: (wide.jelly ? JellyNow.sub : Players.artist)
            elide: Text.ElideRight
            color: Ui.liquid ? Ui.label2 : Qt.alpha(Theme.cream, 0.68)
            font.family: Theme.font
            font.pixelSize: Math.max(10, Math.min(14, wide.height * 0.085)) * host.s
        }
        Text {
            width: parent.width
            visible: wide.len > 0 && wide.height >= 130 * host.s
            text: wide.fmt(wide.pos) + " / " + wide.fmt(wide.len)
            color: Ui.liquid ? Ui.label3 : Qt.alpha(Theme.cream, 0.55)
            font.family: Theme.font
            font.pixelSize: Math.max(10, Math.min(13, wide.height * 0.078)) * host.s
            font.features: { "tnum": 1 }
        }
        Text {
            width: parent.width
            visible: wide.len > 0 && wide.height >= 80 * host.s
            text: { wide.tick; return wide.remainText(wide.len - wide.pos); }
            elide: Text.ElideRight
            color: Ui.liquid ? Ui.label3 : Qt.alpha(Theme.cream, 0.55)
            font.family: Theme.font
            font.pixelSize: Math.max(10, Math.min(11, wide.height * 0.068)) * host.s
            font.features: { "tnum": 1 }
        }
    }

    // Précédent · barre de lecture · suivant
    Item {
        id: wCtl
        anchors.left: wText.left
        anchors.right: wText.right
        anchors.bottom: parent.bottom
        anchors.bottomMargin: wide.vpad
        height: 26 * host.s

        Item {
            id: wPrev
            visible: wide.hasPlaylist
            anchors.left: parent.left
            anchors.verticalCenter: parent.verticalCenter
            width: 18 * host.s
            height: 18 * host.s
            scale: wPrevArea.pressed ? 0.8 : 1
            Behavior on scale { NumberAnimation { duration: Math.round(90 * Motion.mult) } }
            GlyphIcon { anchors.fill: parent; name: "prev"; color: wPrevArea.enabled ? Theme.cream : Qt.alpha(Theme.cream, 0.35) }
            MouseArea {
                id: wPrevArea
                anchors.fill: parent
                anchors.margins: -6 * host.s
                enabled: wide.jelly || (wide.hasPlaylist && wide.mp && wide.mp.canGoPrevious)
                cursorShape: Qt.PointingHandCursor
                onClicked: { if (wide.jelly) JellyNow.prev(); else wide.mp.previous(); }
            }
        }
        Item {
            id: wNext
            visible: wide.hasPlaylist
            anchors.right: parent.right
            anchors.verticalCenter: parent.verticalCenter
            width: 18 * host.s
            height: 18 * host.s
            scale: wNextArea.pressed ? 0.8 : 1
            Behavior on scale { NumberAnimation { duration: Math.round(90 * Motion.mult) } }
            GlyphIcon { anchors.fill: parent; name: "next"; color: wNextArea.enabled ? Theme.cream : Qt.alpha(Theme.cream, 0.35) }
            MouseArea {
                id: wNextArea
                anchors.fill: parent
                anchors.margins: -6 * host.s
                enabled: wide.jelly || (wide.hasPlaylist && wide.mp && wide.mp.canGoNext)
                cursorShape: Qt.PointingHandCursor
                onClicked: { if (wide.jelly) JellyNow.next(); else wide.mp.next(); }
            }
        }

        // Barre : partie lue en onde (s'aplatit en pause), reste en trait droit discret.
        Item {
            id: wSeek
            anchors.left: wPrev.visible ? wPrev.right : parent.left
            anchors.leftMargin: wPrev.visible ? 10 * host.s : 0
            anchors.right: wNext.visible ? wNext.left : parent.right
            anchors.rightMargin: wNext.visible ? 10 * host.s : 0
            anchors.verticalCenter: parent.verticalCenter
            height: parent.height
            Canvas {
                id: wWave
                anchors.fill: parent
                readonly property real frac: wide.frac
                readonly property color accent: wide.tint
                onFracChanged: requestPaint()
                onAccentChanged: requestPaint()
                onWidthChanged: requestPaint()
                onPaint: {
                    // Piste en pilule, partie lue pleine, espace, puis poignée verticale.
                    var ctx = getContext("2d");
                    ctx.reset();
                    var mid = height / 2, th = 7 * host.s, hw = 4 * host.s, hh = Math.min(height * 0.62, 26 * host.s), gap = 3 * host.s;
                    var hx = hw / 2 + (width - hw) * frac, xe = hx - hw / 2 - gap;
                    ctx.lineCap = "round";
                    // reste de la piste : pilule discrète, après la poignée
                    var xs = hx + hw / 2 + gap;
                    if (width - xs > th) {
                        ctx.strokeStyle = Qt.alpha(Theme.cream, 0.26);
                        ctx.lineWidth = th;
                        ctx.beginPath();
                        ctx.moveTo(xs + th / 2, mid);
                        ctx.lineTo(width - th / 2, mid);
                        ctx.stroke();
                    }
                    // partie lue
                    if (xe > th) {
                        ctx.strokeStyle = accent;
                        ctx.lineWidth = th;
                        ctx.beginPath();
                        ctx.moveTo(th / 2, mid);
                        ctx.lineTo(xe - th / 2, mid);
                        ctx.stroke();
                    }
                    // poignée verticale
                    ctx.fillStyle = accent;
                    var rr = hw / 2, hy = mid - hh / 2;
                    ctx.beginPath();
                    ctx.moveTo(hx - hw / 2 + rr, hy);
                    ctx.arcTo(hx + hw / 2, hy, hx + hw / 2, hy + hh, rr);
                    ctx.arcTo(hx + hw / 2, hy + hh, hx - hw / 2, hy + hh, rr);
                    ctx.arcTo(hx - hw / 2, hy + hh, hx - hw / 2, hy, rr);
                    ctx.arcTo(hx - hw / 2, hy, hx + hw / 2, hy, rr);
                    ctx.closePath();
                    ctx.fill();
                }
            }
            MouseArea {
                anchors.fill: parent
                anchors.topMargin: -6 * host.s
                anchors.bottomMargin: -6 * host.s
                enabled: wide.seekable
                cursorShape: Qt.PointingHandCursor
                onClicked: (mouse) => Players.seekTo(mouse.x / width)
            }
        }
    }
}
