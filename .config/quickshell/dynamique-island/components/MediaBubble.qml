import QtQuick
import QtQuick.Effects
import QtQuick.Shapes
import Quickshell
import Quickshell.Widgets
import Quickshell.Io
import Quickshell.Networking
import Quickshell.Services.Mpris
import "../Singletons"

/**
 * Capsule média, accrochée au bord GAUCHE du pill (même ancrage au sommet
 * que [[wifiBubble]], pas de glissement quand l'île se déplie) : icône du
 * lecteur, titre et artiste, comme la capsule du débit Jellyfin à droite.
 * Au survol elle ouvre la carte média ; un clic l'épingle.
 * Visible uniquement s'il y a un média (voir pill.hasMedia).
 */
Rectangle {
    id: mb
    /** L'île (Pill) : donnée par chaque utilisation (host: pill). */
    property var host: null
    property var peekTimer: null
    readonly property bool hoverOn: mediaBubbleHover.hovered
    readonly property bool shown: !host.fullscreenMon && (host.hasMediaStable || host.jellyOnly) && !host.stripBar && !host.v2
    // Au-dessus de l'anneau de progression (Canvas déclaré après, qui
    // captait le survol : ni agrandissement, ni mini-capsule).
    z: 3
    property real bubR: (mediaBubbleHover.hovered ? (Ui.liquid ? 18 : 16.5) : (Ui.liquid ? 16 : 15)) * host.s
    readonly property bool stretched: shown && hoverOn && stretchText.text.length > 0
    /** Position sans étirement : la carte et les bulles de gauche s'y alignent. */
    readonly property real anchorX: Math.round(-discD - host.bubGap - host.stripLeftW)
    width: discD + (stretched ? Math.round(stretchText.width + 12 * host.s) : 0)
    Behavior on width { NumberAnimation { duration: Motion.standard; easing.type: Easing.OutCubic } }
    height: discD
    Text {
        id: stretchText
        x: 11 * host.s
        anchors.verticalCenter: parent.verticalCenter
        width: Math.min(implicitWidth, 200 * host.s)
        elide: Text.ElideRight
        text: host.jellyOnly ? JellyNow.title : Players.shownTitle
        color: Theme.cream
        font.family: Theme.font
        font.pixelSize: 11 * host.s
        font.weight: Font.DemiBold
        opacity: mb.stretched ? 1 : 0
        visible: mb.width > mb.discD + 4
        Behavior on opacity { NumberAnimation { duration: Motion.fast } }
    }
    radius: height / 2
    clip: true
    x: Math.round(-width - host.bubGap - host.stripLeftW + (1 - pop) * (host.bubGap + discD * 0.85))
    /** Sortie de la pilule : 0 = fondue dedans, 1 = à sa place. */
    property real pop: shown ? 1 : 0
    Behavior on pop { NumberAnimation { duration: Motion.ms(560); easing.type: Easing.OutBack; easing.overshoot: 1.3 } }
    // Enfoncement au clic.
    property real press: mediaBubbleArea.pressed ? 0.86 : 1
    Behavior on press { NumberAnimation { duration: Motion.ms(160); easing.type: Easing.OutBack } }
    scale: (0.55 + 0.45 * Math.min(1, pop)) * press
    anchors.top: parent.top
    anchors.topMargin: Math.round(host.restH / 2 - bubR)
    visible: opacity > 0.01
    opacity: (host ? host.osdFade : 1) * Math.max(0, Math.min(1, pop * 2))
    border.width: 1.5
    border.color: Ui.liquid ? "transparent" : Ui.edge
    /** Style Material : la forme ondule, y compris au survol (voir Capsule.qml / WavyShape.qml). */
    property real waveAmp: 0   // bulle ronde : seule l'onde de l'anneau bouge
    Behavior on waveAmp { NumberAnimation { duration: Motion.fast; easing.type: Motion.easeStandard } }
    readonly property bool waving: waveAmp > 0.02
    color: "transparent"
    WavyShape {
        anchors.fill: parent
        visible: mb.waving
        s: host.s
        radius: mb.radius
        fill: Qt.alpha(Theme.cardTop, 1)
        amp: mb.waveAmp
    }
    // (le liseré de verre est dessiné par le bord intérieur, au-dessus de l'icône)
    gradient: waving ? null : mediaBubbleGlass
    Gradient {
        id: mediaBubbleGlass
        GradientStop { position: 0.0; color: Ui.liquid ? Ui.glassTop : (Ui.flat ? (Qt.alpha(Theme.cardTop, Ui.material ? 1 : Ui.fillAlpha)) : (Qt.alpha(Theme.cardTop, Ui.material ? 1 : Ui.fillAlpha))) }
        GradientStop { position: 1.0; color: Ui.liquid ? Ui.glassBot : (Ui.flat ? (Qt.alpha(Theme.cardTop, Ui.material ? 1 : Ui.fillAlpha)) : (Qt.alpha(Theme.cardBot, Ui.material ? 1 : Ui.fillAlpha))) }
    }
    Behavior on bubR { NumberAnimation { duration: Motion.fast; easing.type: Motion.easeStandard } }

    /** Seulement le logo du lecteur (spotify, youtube, jellyfin, vlc, mpv ; note de musique sinon), à la taille du symbole wifi : titre et artiste sont dans la mini-capsule du survol. */
    /** Disque côté pilule : pochette fixe (elle ne tourne plus, demande du 16/12/2026). */
    readonly property real discD: Math.round(bubR) * 2
    readonly property string artSource: host.jellyOnly ? JellyNow.art : Players.artUrl
    readonly property bool mediaPlaying: host.jellyOnly ? !JellyNow.paused : Players.playing
    Item {
        id: disc
        anchors.right: parent.right
        anchors.verticalCenter: parent.verticalCenter
        width: mb.discD
        height: mb.discD

        ClippingRectangle {
            id: coverDisc
            anchors.fill: parent
            anchors.margins: 1.5
            radius: width / 2
            color: "transparent"
            visible: coverImg.status === Image.Ready
            Image {
                id: coverImg
                anchors.fill: parent
                source: mb.artSource
                sourceSize: Qt.size(96, 96)
                fillMode: Image.PreserveAspectCrop
                asynchronous: true
            }
        }
    }

    GlyphIcon {
        id: mediaInfo
        parent: disc
        visible: !coverDisc.visible
        anchors.centerIn: parent
        // 16 px : le dessin occupe ~80 % de sa boîte, soit la même emprise visuelle que le symbole wifi (~13 px).
        width: (Ui.liquid ? 21 : 20) * host.s
        height: width
        forceMaterial: true
        name: host.jellyOnly ? "jellyfin" : (Players.brand || "music")
        color: Ui.material ? ((host.jellyOnly ? !JellyNow.paused : Players.playing) ? Theme.vermLit : Theme.cream) : ((host.jellyOnly ? !JellyNow.paused : Players.playing) ? host.mediaTint : Theme.cream)
        stroke: 2.2
    }
    // Bord de la capsule
    Rectangle {
        anchors.fill: parent
        radius: width / 2
        color: "transparent"
        border.width: 1.5
        border.color: Ui.liquid ? "transparent" : Ui.edge
        GlassRim {}
    }

    /** Survol par HoverHandler et non MouseArea.containsMouse : la
     *  pastille est hors de la forme du pill et un autre élément captait
     *  le survol (la MouseArea ne le voyait jamais → ni agrandissement,
     *  ni mini-capsule). Un HoverHandler le reçoit quoi qu'il y ait
     *  au-dessus. Marge identique à celle de la MouseArea. */
    HoverHandler {
        id: mediaBubbleHover
        margin: host.bubGap
        enabled: mb.shown
        onHoveredChanged: mb.peekTimer.restart()
    }
    MouseArea {
        id: mediaBubbleArea
        onPressed: (e) => { var p = mapToItem(ripple.parent, e.x, e.y); ripple.play(p.x, p.y); }
        anchors.fill: parent
        /** Même raisonnement que wifiBubbleArea : étendue exactement de
         *  l'écart pill-bulle pour que hover/clic basculent ensemble sans
         *  faire gonfler le pill en mode hover le temps d'une frame. */
        anchors.margins: -host.bubGap
        enabled: mb.shown
        hoverEnabled: true
        acceptedButtons: Qt.LeftButton | Qt.RightButton
        cursorShape: Qt.PointingHandCursor
        /** Gauche : affiche / masque la carte média (plus de pause au clic).
         *  Droit : ramène sur la fenêtre du lecteur si on n'y est pas. */
        onClicked: (e) => {
            if (e.button === Qt.RightButton) {
                host.focusPlayerWindow();
                return;
            }
            // Ouverte par le survol : le clic l'épingle ; épinglée : le clic la ferme.
            if (host.mediaCardOpen && !host.mediaCardPinned) {
                host.mediaCardPinned = true;
            } else {
                host.mediaCardOpen = !host.mediaCardOpen;
                host.mediaCardPinned = host.mediaCardOpen;
            }
        }
        /** Molette : lecteur suivant / précédent quand plusieurs jouent
         *  (remplace l'ancien sélecteur à points de la carte). */
        onWheel: (wheel) => {
            var l = Players.pickable;
            if (l.length < 2)
                return;
            var i = Math.max(0, l.indexOf(Players.active));
            i = (i + (wheel.angleDelta.y < 0 ? 1 : -1) + l.length) % l.length;
            Players.switchTo(l[i]);
        }
    }

    BubbleRipple { id: ripple; anchors.fill: parent; radius: height / 2 }
}
