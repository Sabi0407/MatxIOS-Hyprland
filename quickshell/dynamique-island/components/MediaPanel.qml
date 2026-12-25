import QtQuick
import QtQuick.Effects
import Quickshell
import Quickshell.Services.Mpris
import "../Singletons"

/**
 * Média : pochette plein cadre en fond (floutée façon verre, glisse en
 * fondu au changement de morceau), titre en gras / artiste / album
 * (coupés par « … »), barre de progression en onde cliquable (seek) avec
 * temps écoulé / durée, précédent / lecture / suivant (précédent et
 * suivant seulement avec une playlist). Couleurs tirées de la pochette
 * (pill.mediaAccent). Changer de lecteur : molette sur la pastille.
 * Cliquer la pochette/le titre relève la fenêtre du lecteur (mp.raise()).
 *
 * Composant partagé plutôt que dupliqué : instancié en compact dans la
 * carte wifi ET en grand format dans sa propre bulle/carte à gauche du
 * pill (voir mediaBubble/mediaCard plus bas) — `panelHeight` ajuste la
 * taille de la pochette selon l'usage, `activeCard` indique si SA carte
 * hôte est bien ouverte (coupe le flou GPU sinon, même si l'autre carte,
 * elle, est ouverte).
 */
Rectangle {
    id: panel
    /** L'île (Pill) : donnée par chaque utilisation (host: pill). */
    property var host: null
    property real panelHeight: 130 * host.s
    property real panelRadius: 32 * host.s
    property bool activeCard: true
    /** Tourne-disque (Spotify avec pochette) : seulement dans la grande
     *  carte média, pas dans la version compacte de la carte wifi. */
    property bool showVinyl: false
    readonly property bool vinylOn: showVinyl && host.hasMedia && Players.brand === "spotify" && vinylArt.status === Image.Ready
    readonly property var mp: Players.active
    /** Prev/next n'a de sens que pour une source à playlist (Spotify) ;
     *  sur une vidéo/film seule (mpv, Jellyfin, un onglet YouTube) ±10s
     *  est bien plus utile — les deux boutons changent de rôle selon ce
     *  que le lecteur expose vraiment. */
    readonly property bool hasPlaylist: mp && (mp.canGoNext || mp.canGoPrevious)
    /** Présentation selon la place (centre de contrôle redimensionnable) : bande basse (pochette, titre,
     *  boutons), petit carré (lecture seule), sinon la carte complète. Les seuils restent sous la taille de
     *  la carte média habituelle, qui garde donc sa présentation complète. */
    readonly property bool compactMode: height > 0 && height < 100 * host.s
    readonly property bool miniMode: compactMode && width < 170 * host.s


    /** « fin 03:12 » : heure d'arrivée si la lecture continue maintenant (la bulle n'affiche plus les minutes restantes). */
    function fmtEnd(sec) {
        var m = Math.max(0, Math.ceil(sec / 60));
        var e = new Date(Date.now() + Math.max(0, sec) * 1000);
        return "fin " + ("0" + e.getHours()).slice(-2) + ":" + ("0" + e.getMinutes()).slice(-2);
    }

    function fmtTime(sec) {
        var s = Math.max(0, Math.round(sec));
        var h = Math.floor(s / 3600);
        var m = Math.floor((s % 3600) / 60);
        var r = s % 60;
        // À partir d'une heure : h:mm:ss (pas 95:20) ; en dessous : m:ss.
        return h > 0 ? h + ":" + (m < 10 ? "0" + m : m) + ":" + (r < 10 ? "0" + r : r) : m + ":" + (r < 10 ? "0" + r : r);
    }

    width: parent.width
    visible: opacity > 0.01
    opacity: host.hasMedia ? 1 : 0
    height: host.hasMedia ? panel.panelHeight : 0
    radius: panel.panelRadius
    clip: true
    color: Theme.tileBg
    Behavior on opacity { NumberAnimation { duration: Motion.fast } }
    Behavior on height { NumberAnimation { duration: Motion.fast; easing.type: Motion.easeStandard } }

    /** Pochette floutée en fond. Changement de morceau : l'ancienne
     *  glisse vers la gauche en s'effaçant, la nouvelle apparaît en
     *  fondu. Flou façon verre sur le calque commun ; coupé quand la
     *  carte hôte est repliée (pas de FBO GPU pour rien). */
    property string shownArt: ""
    Item {
        id: panelArtLayer
        anchors.fill: parent
        layer.enabled: host.hasMedia && panel.activeCard
        layer.effect: MultiEffect {
            blurEnabled: true
            blur: 0.5
            blurMax: 32
        }
        Image {
            id: panelArtPrev
            width: parent.width
            height: parent.height
            opacity: 0
            visible: opacity > 0.01
            fillMode: Image.PreserveAspectCrop
            asynchronous: true
            sourceSize: Qt.size(Math.ceil(width * 1.5), Math.ceil(height * 1.5))
        }
        Image {
            id: panelArt
            anchors.fill: parent
            source: Players.artUrl
            visible: host.hasMedia && status === Image.Ready
            fillMode: Image.PreserveAspectCrop
            asynchronous: true
            sourceSize: Qt.size(Math.ceil(width * 1.5), Math.ceil(height * 1.5))
        }
    }
    ParallelAnimation {
        id: artSwap
        NumberAnimation { target: panelArtPrev; property: "opacity"; from: 1; to: 0; duration: Motion.morph; easing.type: Easing.OutCubic }
        NumberAnimation { target: panelArtPrev; property: "x"; from: 0; to: -panel.width * 0.25; duration: Motion.morph; easing.type: Easing.OutCubic }
        NumberAnimation { target: panelArt; property: "opacity"; from: 0; to: 1; duration: Motion.morph; easing.type: Easing.OutCubic }
    }
    Connections {
        target: Players
        function onArtUrlChanged() {
            if (panel.shownArt.length && panel.shownArt !== Players.artUrl && panel.activeCard) {
                panelArtPrev.source = panel.shownArt;
                artSwap.restart();
            }
            panel.shownArt = Players.artUrl;
        }
        function onTitleChanged() { if (panel.activeCard) headerSwap.restart(); }
    }
    Component.onCompleted: shownArt = Players.artUrl
    /** Repli quand le lecteur ne fournit pas de pochette (mpv sur un
     *  fichier local, par ex. : mpv-mpris ne remonte pas de art) :
     *  l'icône de l'appli plutôt qu'un rectangle vide. */
    Image {
        anchors.centerIn: parent
        width: parent.width * 0.35
        height: width
        source: Players.appIconFor(Players.active)
        fillMode: Image.PreserveAspectFit
        asynchronous: true
        smooth: true
        visible: host.hasMedia && panelArt.status !== Image.Ready && status === Image.Ready
    }
    Rectangle {
        anchors.fill: parent
        color: "black"
        opacity: host.hasMedia ? 0.3 : 0
    }

    /** Clic sur la zone titre/pochette : relève la fenêtre du lecteur.
     *  Sous les boutons/badge/sélecteur (qui ont leurs propres
     *  MouseArea) grâce à l'ordre de déclaration. */
    MouseArea {
        anchors.fill: parent
        enabled: host.hasMedia && panel.mp && panel.mp.canRaise
        cursorShape: Qt.PointingHandCursor
        onClicked: panel.mp.raise()
    }

    /**
     * Tourne-disque (Spotify) : vinyle noir à sillons, pochette en
     * étiquette au centre ; tourne pendant la lecture (33 tours ≈ 1,8 s
     * par tour, ralenti ici à 4 s pour rester doux), s'arrête en pause
     * sans revenir à zéro. Reflet fixe par-dessus (il ne tourne pas, comme
     * sur un vrai disque) et bras de lecture qui se pose / se relève.
     */
    Item {
        id: turntable
        visible: panel.vinylOn
        opacity: panel.vinylOn ? 1 : 0
        Behavior on opacity { NumberAnimation { duration: Motion.standard } }
        width: 104 * host.s
        height: width
        anchors.right: parent.right
        anchors.top: parent.top
        anchors.rightMargin: 14 * host.s
        anchors.topMargin: 12 * host.s

        // Ombre portée du disque
        Rectangle {
            anchors.centerIn: parent
            anchors.verticalCenterOffset: 3 * host.s
            width: parent.width
            height: width
            radius: width / 2
            color: Qt.alpha("black", 0.45)
            layer.enabled: panel.vinylOn
            layer.effect: MultiEffect { blurEnabled: true; blur: 0.6; blurMax: 16 }
        }

        Item {
            id: disc
            anchors.fill: parent
            // Vinyle : noir profond + sillons (cercles fins alternés)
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
                    // bord biseauté
                    ctx.strokeStyle = "rgba(255,255,255,0.10)";
                    ctx.lineWidth = 1.2;
                    ctx.beginPath(); ctx.arc(c, c, c - 0.8, 0, 2 * Math.PI); ctx.stroke();
                }
            }
            // Étiquette = pochette en rond
            Image {
                id: vinylArt
                anchors.centerIn: parent
                width: parent.width * 0.40
                height: width
                source: panel.showVinyl ? Players.artUrl : ""
                fillMode: Image.PreserveAspectCrop
                asynchronous: true
                sourceSize: Qt.size(160, 160)
                visible: false
            }
            Item {
                id: vinylMask
                anchors.fill: vinylArt
                layer.enabled: true
                visible: false
                Rectangle { anchors.fill: parent; radius: width / 2; color: "black" }
            }
            MultiEffect {
                anchors.fill: vinylArt
                source: vinylArt
                maskEnabled: true
                maskSource: vinylMask
                maskThresholdMin: 0.5
                maskSpreadAtMin: 1.0
            }
            // Anneau autour de l'étiquette + trou central
            Rectangle {
                anchors.centerIn: parent
                width: parent.width * 0.42
                height: width
                radius: width / 2
                color: "transparent"
                border.width: 1
                border.color: Qt.alpha(host.mediaTint, 0.55)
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
        }

        // Reflet fixe (ne tourne pas) : arc clair en haut à gauche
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

        // Bras de lecture : pivot en haut à droite, se pose en lecture
        Item {
            id: tonearm
            width: 12 * host.s
            height: 12 * host.s
            x: parent.width - 4 * host.s
            y: -6 * host.s
            Rectangle {
                // pivot
                anchors.centerIn: parent
                width: parent.width
                height: width
                radius: width / 2
                color: Theme.cardTop
                border.width: 1.5
                border.color: Qt.alpha("white", 0.35)
            }
            Item {
                id: armBody
                x: parent.width / 2
                y: parent.height / 2
                // lecture : posé sur les sillons ; pause : relevé à côté du disque
                rotation: Players.playing && panel.vinylOn ? 20 : -12
                Behavior on rotation { NumberAnimation { duration: Motion.ms(650); easing.type: Easing.InOutCubic } }
                // tige
                Rectangle {
                    x: -1.5 * host.s
                    width: 3 * host.s
                    height: 62 * host.s
                    radius: width / 2
                    color: Qt.alpha("white", 0.75)
                }
                // tête de lecture
                Rectangle {
                    x: -4.5 * host.s
                    y: 58 * host.s
                    width: 9 * host.s
                    height: 14 * host.s
                    radius: 2.5 * host.s
                    color: host.mediaTint
                    border.width: 1
                    border.color: Qt.alpha("black", 0.4)
                }
            }
        }
    }

    Column {
        id: panelHeader
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.top: parent.top
        anchors.topMargin: 12 * host.s
        anchors.leftMargin: 12 * host.s
        // Place laissée au tourne-disque à droite
        anchors.rightMargin: (panel.vinylOn ? 12 + 104 + 10 : 12) * host.s
        spacing: 2 * host.s
        visible: host.hasMedia && !panel.compactMode
        transform: Translate { id: headerShift }
        // Changement de morceau : le texte remonte en fondu
        ParallelAnimation {
            id: headerSwap
            NumberAnimation { target: panelHeader; property: "opacity"; from: 0; to: 1; duration: Motion.morph; easing.type: Easing.OutCubic }
            NumberAnimation { target: headerShift; property: "y"; from: 8 * host.s; to: 0; duration: Motion.morph; easing.type: Easing.OutCubic }
        }

        Text {
            width: parent.width
            text: Players.shownTitle
            elide: Text.ElideMiddle
            color: Theme.cream
            font.family: Theme.font
            font.pixelSize: 13.5 * host.s
            font.weight: Font.Bold
        }
        Text {
            width: parent.width
            visible: text.length > 0
            text: Players.artist
            elide: Text.ElideRight
            color: Qt.alpha(Theme.cream, 0.72)
            font.family: Theme.font
            font.pixelSize: 10 * host.s
        }
        Text {
            width: parent.width
            visible: text.length > 0 && text !== Players.title && panel.height >= 150 * host.s
            text: Players.album
            elide: Text.ElideRight
            color: Qt.alpha(Theme.cream, 0.45)
            font.family: Theme.font
            font.pixelSize: 10 * host.s
        }
    }

    Column {
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.bottom: parent.bottom
        anchors.margins: 10 * host.s
        spacing: 4 * host.s
        visible: host.hasMedia && !panel.compactMode

        Item {
            id: panelSeek
            width: parent.width
            height: (Ui.bold ? 16 : 10) * host.s
            readonly property bool seekable: Players.lengthSec > 0 && panel.mp && panel.mp.canSeek
            readonly property real frac: Players.lengthSec > 0 ? Math.max(0, Math.min(1, Players.livePos / Players.lengthSec)) : 0

            /** Partie écoulée en trait plein, reste en trait discret. */
            Canvas {
                id: panelWave
                anchors.fill: parent
                readonly property bool mat: Ui.bold
                onMatChanged: requestPaint()
                readonly property real frac: panelSeek.frac
                readonly property color accent: host.mediaTint
                onFracChanged: requestPaint()
                onAccentChanged: requestPaint()
                onWidthChanged: requestPaint()
                onPaint: {
                    var ctx = getContext("2d");
                    ctx.reset();
                    var mid = height / 2, x1 = width * frac, lw = 2.2 * host.s;
                    if (mat) {
                        // Material : piste épaisse en pilule, partie lue à la couleur générée, poignée verticale (comme les curseurs de la carte).
                        var th = 8 * host.s, r = th / 2, hw = 4 * host.s, gap = 3 * host.s;
                        var pill_ = function (x0, x1_, y0, y1, rr) {
                            ctx.beginPath();
                            ctx.moveTo(x0 + rr, y0); ctx.lineTo(x1_ - rr, y0); ctx.arcTo(x1_, y0, x1_, y0 + rr, rr);
                            ctx.lineTo(x1_, y1 - rr); ctx.arcTo(x1_, y1, x1_ - rr, y1, rr);
                            ctx.lineTo(x0 + rr, y1); ctx.arcTo(x0, y1, x0, y1 - rr, rr);
                            ctx.lineTo(x0, y0 + rr); ctx.arcTo(x0, y0, x0 + rr, y0, rr);
                            ctx.closePath(); ctx.fill();
                        };
                        ctx.fillStyle = Ui.trackColor;
                        pill_(0, width, mid - r, mid + r, r);
                        ctx.fillStyle = Ui.sliderFill;
                        if (x1 - gap - hw / 2 > r) {
                            pill_(0, x1 - gap - hw / 2, mid - r, mid + r, r);
                        }
                        if (Ui.liquid) {
                            // Verre liquide : bouton rond clair à halo d'accent
                            var d = th + 6 * host.s, cx = Math.max(d / 2, Math.min(width - d / 2, x1));
                            ctx.fillStyle = Qt.alpha(Ui.sliderFill, 0.35);
                            ctx.beginPath(); ctx.arc(cx, mid, d / 2 + 3 * host.s, 0, 2 * Math.PI); ctx.fill();
                            ctx.fillStyle = Theme.bright;
                            ctx.beginPath(); ctx.arc(cx, mid, d / 2, 0, 2 * Math.PI); ctx.fill();
                            return;
                        }
                        var hh = th + 8 * host.s;
                        pill_(Math.max(0, Math.min(width - hw, x1 - hw / 2)), Math.max(0, Math.min(width - hw, x1 - hw / 2)) + hw, mid - hh / 2, mid + hh / 2, hw / 2);
                        return;
                    }
                    ctx.lineCap = "round";
                    ctx.lineWidth = lw;
                    ctx.strokeStyle = Qt.alpha(Theme.cream, 0.25);
                    ctx.beginPath();
                    ctx.moveTo(Math.min(width - lw, x1 + 4 * host.s), mid);
                    ctx.lineTo(width - lw / 2, mid);
                    ctx.stroke();
                    if (x1 > lw) {
                        ctx.strokeStyle = accent;
                        ctx.beginPath();
                        ctx.moveTo(lw / 2, mid);
                        ctx.lineTo(x1, mid);
                        ctx.stroke();
                        // tête de lecture
                        ctx.fillStyle = accent;
                        ctx.beginPath();
                        ctx.arc(x1, mid, 3 * host.s, 0, 2 * Math.PI);
                        ctx.fill();
                    }
                }
            }

            /** Piste tactile plus généreuse que le trait visible, pour ne
             *  pas avoir à viser au pixel près. */
            MouseArea {
                anchors.fill: parent
                anchors.topMargin: -6 * host.s
                anchors.bottomMargin: -6 * host.s
                enabled: panelSeek.seekable
                cursorShape: Qt.PointingHandCursor
                onClicked: (mouse) => Players.seekTo(mouse.x / width)
            }
        }

        Item {
            width: parent.width
            height: panelElapsed.implicitHeight
            visible: Players.lengthSec > 0 && panel.height >= 135 * host.s

            Text {
                id: panelElapsed
                anchors.left: parent.left
                text: panel.fmtTime(Players.livePos)
                color: Qt.alpha(Theme.cream, 0.7)
                font.family: Theme.font
                font.pixelSize: 10 * host.s
                font.features: { "tnum": 1 }
            }
            // Temps restant, au centre (même taille et même teinte que le temps écoulé et la durée).
            Text {
                anchors.horizontalCenter: parent.horizontalCenter
                text: panel.fmtEnd(Players.lengthSec - Players.livePos)
                color: Qt.alpha(Theme.cream, 0.7)
                font.family: Theme.font
                font.pixelSize: 10 * host.s
                font.weight: Font.Medium
                font.features: { "tnum": 1 }
            }
            Text {
                anchors.right: parent.right
                text: panel.fmtTime(Players.lengthSec)
                color: Qt.alpha(Theme.cream, 0.7)
                font.family: Theme.font
                font.pixelSize: 10 * host.s
                font.features: { "tnum": 1 }
            }
        }

        Item {
            width: parent.width
            height: panelControls.height

            Row {
                id: panelControls
                anchors.horizontalCenter: parent.horizontalCenter
                spacing: 16 * host.s

                // Sans playlist (vidéo seule) : pas de bouton, la barre suffit
                Item {
                    anchors.verticalCenter: parent.verticalCenter
                    visible: panel.hasPlaylist
                    width: 17 * host.s
                    height: 17 * host.s

                    GlyphIcon {
                        anchors.fill: parent
                        name: "prev"
                        color: panelPrevArea.enabled ? Theme.cream : Qt.alpha(Theme.cream, 0.35)
                    }
                    scale: panelPrevArea.pressed ? 0.8 : 1
                    Behavior on scale { NumberAnimation { duration: Math.round(90 * Motion.mult) } }
                    MouseArea {
                        id: panelPrevArea
                        anchors.fill: parent
                        anchors.margins: -6 * host.s
                        enabled: host.jellyOnly || (panel.hasPlaylist && panel.mp && panel.mp.canGoPrevious)
                        cursorShape: Qt.PointingHandCursor
                        onClicked: { if (host.jellyOnly) JellyNow.prev(); else panel.mp.previous(); }
                    }
                }

                Rectangle {
                    anchors.verticalCenter: parent.verticalCenter
                    width: 30 * host.s
                    height: 30 * host.s
                    radius: width / 2
                    color: host.mediaTint
                    scale: panelPlayArea.pressed ? 0.88 : 1
                    Behavior on scale { NumberAnimation { duration: Math.round(90 * Motion.mult) } }

                    GlyphIcon {
                        anchors.centerIn: parent
                        width: 14 * host.s
                        height: 14 * host.s
                        name: (host.jellyOnly ? !JellyNow.paused : Players.playing) ? "pause" : "play"
                        color: Theme.cream
                    }
                    MouseArea {
                        id: panelPlayArea
                        anchors.fill: parent
                        enabled: host.jellyOnly || (panel.mp && panel.mp.canTogglePlaying)
                        cursorShape: Qt.PointingHandCursor
                        // Jellyfin ne s'annonce pas à MPRIS : sa pause passe par le serveur / la touche Espace (JellyNow).
                        onClicked: { if (host.jellyOnly) JellyNow.toggle(); else panel.mp.togglePlaying(); }
                    }
                }

                // Sans playlist (vidéo seule) : pas de bouton, la barre suffit
                Item {
                    anchors.verticalCenter: parent.verticalCenter
                    visible: panel.hasPlaylist
                    width: 17 * host.s
                    height: 17 * host.s

                    GlyphIcon {
                        anchors.fill: parent
                        name: "next"
                        color: panelNextArea.enabled ? Theme.cream : Qt.alpha(Theme.cream, 0.35)
                    }
                    scale: panelNextArea.pressed ? 0.8 : 1
                    Behavior on scale { NumberAnimation { duration: Math.round(90 * Motion.mult) } }
                    MouseArea {
                        id: panelNextArea
                        anchors.fill: parent
                        anchors.margins: -6 * host.s
                        enabled: host.jellyOnly || (panel.hasPlaylist && panel.mp && panel.mp.canGoNext)
                        cursorShape: Qt.PointingHandCursor
                        onClicked: { if (host.jellyOnly) JellyNow.next(); else panel.mp.next(); }
                    }
                }

            }

            // Plusieurs médias en cours : sélecteur à gauche des commandes.
            MediaSwitch {
                s: host.s
                anchors.left: parent.left
                anchors.verticalCenter: parent.verticalCenter
            }

            // Vidéo locale (mpv) : le logo × ferme le lecteur (MPRIS Quit si accepté, sinon on arrête mpv).
            Item {
                anchors.right: parent.right
                anchors.verticalCenter: parent.verticalCenter
                visible: Players.video !== null
                width: 17 * host.s
                height: 17 * host.s
                GlyphIcon {
                    anchors.fill: parent
                    name: "close"
                    color: panelQuitArea.containsMouse ? Theme.stateBad : Qt.alpha(Theme.cream, 0.7)
                    stroke: 1.9
                    Behavior on color { ColorAnimation { duration: Motion.fast } }
                }
                scale: panelQuitArea.pressed ? 0.8 : 1
                Behavior on scale { NumberAnimation { duration: Math.round(90 * Motion.mult) } }
                MouseArea {
                    id: panelQuitArea
                    anchors.fill: parent
                    anchors.margins: -6 * host.s
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: {
                        if (panel.mp && panel.mp.canQuit)
                            panel.mp.quit();
                        else
                            Quickshell.execDetached(["pkill", "-x", "mpv"]);
                    }
                }
                Tooltip { s: host.s; placement: "above"; title: "Quitter la vidéo"; show: panelQuitArea.containsMouse }
            }
        }
    }

    // ── Présentation compacte (bande basse ou petit carré) ──
    Item {
        id: compactRow
        visible: host.hasMedia && panel.compactMode
        anchors.fill: parent
        anchors.margins: 8 * host.s
        anchors.bottomMargin: 10 * host.s

        // Pochette nette aux coins arrondis (bande seulement)
        Item {
            id: cArtBox
            visible: !panel.miniMode && compactRow.height >= 28 * host.s
            anchors.left: parent.left
            anchors.verticalCenter: parent.verticalCenter
            width: visible ? Math.min(parent.height, 64 * host.s) : 0
            height: width
            Image {
                id: cArt
                anchors.fill: parent
                source: Players.artUrl
                fillMode: Image.PreserveAspectCrop
                asynchronous: true
                sourceSize: Qt.size(128, 128)
                visible: false
            }
            Item {
                id: cArtMask
                anchors.fill: parent
                layer.enabled: true
                visible: false
                Rectangle { anchors.fill: parent; radius: 8 * host.s; color: "black" }
            }
            MultiEffect {
                anchors.fill: parent
                visible: cArt.status === Image.Ready
                source: cArt
                maskEnabled: true
                maskSource: cArtMask
                maskThresholdMin: 0.5
                maskSpreadAtMin: 1.0
            }
            Rectangle {
                anchors.fill: parent
                visible: cArt.status !== Image.Ready
                radius: 8 * host.s
                color: Qt.alpha(host.mediaTint, 0.35)
                GlyphIcon { anchors.centerIn: parent; width: parent.width * 0.45; height: width; name: "music"; color: Theme.cream }
            }
        }

        Column {
            visible: !panel.miniMode
            anchors.left: cArtBox.right
            anchors.leftMargin: cArtBox.width > 0 ? 10 * host.s : 2 * host.s
            anchors.right: cCtl.left
            anchors.rightMargin: 8 * host.s
            anchors.verticalCenter: parent.verticalCenter
            spacing: 1 * host.s
            Text {
                width: parent.width
                text: Players.shownTitle
                elide: Text.ElideRight
                color: Theme.cream
                font.family: Theme.font
                font.pixelSize: 12 * host.s
                font.weight: Font.Bold
            }
            Text {
                width: parent.width
                visible: text.length > 0
                text: Players.artist
                elide: Text.ElideRight
                color: Qt.alpha(Theme.cream, 0.72)
                font.family: Theme.font
                font.pixelSize: 10 * host.s
            }
        }

        Row {
            id: cCtl
            x: panel.miniMode ? (parent.width - width) / 2 : parent.width - width
            anchors.verticalCenter: parent.verticalCenter
            spacing: 10 * host.s
            Item {
                anchors.verticalCenter: parent.verticalCenter
                visible: panel.hasPlaylist && !panel.miniMode && compactRow.width >= 210 * host.s
                width: 15 * host.s
                height: 15 * host.s
                GlyphIcon { anchors.fill: parent; name: "prev"; color: cPrev.enabled ? Theme.cream : Qt.alpha(Theme.cream, 0.35) }
                MouseArea {
                    id: cPrev
                    anchors.fill: parent
                    anchors.margins: -6 * host.s
                    enabled: host.jellyOnly || (panel.mp && panel.mp.canGoPrevious)
                    cursorShape: Qt.PointingHandCursor
                    onClicked: { if (host.jellyOnly) JellyNow.prev(); else panel.mp.previous(); }
                }
            }
            Rectangle {
                anchors.verticalCenter: parent.verticalCenter
                width: Math.min(30 * host.s, compactRow.height)
                height: width
                radius: width / 2
                color: host.mediaTint
                scale: cPlay.pressed ? 0.88 : 1
                Behavior on scale { NumberAnimation { duration: Math.round(90 * Motion.mult) } }
                GlyphIcon {
                    anchors.centerIn: parent
                    width: parent.width * 0.46
                    height: width
                    name: (host.jellyOnly ? !JellyNow.paused : Players.playing) ? "pause" : "play"
                    color: Theme.cream
                }
                MouseArea {
                    id: cPlay
                    anchors.fill: parent
                    enabled: host.jellyOnly || (panel.mp && panel.mp.canTogglePlaying)
                    cursorShape: Qt.PointingHandCursor
                    onClicked: { if (host.jellyOnly) JellyNow.toggle(); else panel.mp.togglePlaying(); }
                }
            }
            Item {
                anchors.verticalCenter: parent.verticalCenter
                visible: panel.hasPlaylist && !panel.miniMode
                width: 15 * host.s
                height: 15 * host.s
                GlyphIcon { anchors.fill: parent; name: "next"; color: cNext.enabled ? Theme.cream : Qt.alpha(Theme.cream, 0.35) }
                MouseArea {
                    id: cNext
                    anchors.fill: parent
                    anchors.margins: -6 * host.s
                    enabled: host.jellyOnly || (panel.mp && panel.mp.canGoNext)
                    cursorShape: Qt.PointingHandCursor
                    onClicked: { if (host.jellyOnly) JellyNow.next(); else panel.mp.next(); }
                }
            }
        }
    }
    // Avancement : fin trait en bas de la bande
    Rectangle {
        visible: host.hasMedia && panel.compactMode && Players.lengthSec > 0
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.bottom: parent.bottom
        anchors.leftMargin: 10 * host.s
        anchors.rightMargin: 10 * host.s
        anchors.bottomMargin: 4 * host.s
        height: 3 * host.s
        radius: height / 2
        color: Qt.alpha(Theme.cream, 0.18)
        Rectangle {
            width: parent.width * (Players.lengthSec > 0 ? Math.max(0, Math.min(1, Players.livePos / Players.lengthSec)) : 0)
            height: parent.height
            radius: height / 2
            color: host.mediaTint
        }
    }
}
