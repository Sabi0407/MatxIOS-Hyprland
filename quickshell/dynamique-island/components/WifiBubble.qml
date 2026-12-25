import QtQuick
import QtQuick.Effects
import QtQuick.Shapes
import Quickshell
import Quickshell.Io
import Quickshell.Networking
import Quickshell.Services.Mpris
import "../Singletons"

/**
 * Bulle wifi indépendante accrochée au bord droit du pill — son propre
 * module, pas un enfant de Row, pour qu'elle ne fasse jamais grossir ou
 * rétrécir le pill lui-même. Toujours visible tant qu'un périphérique
 * wifi existe, hover ou pas.
 */
Rectangle {
    id: wb
    /** L'île (Pill) : donnée par chaque utilisation (host: pill). */
    property var host: null
    readonly property bool areaHovered: wifiBubbleArea.containsMouse
    readonly property bool shown: !host.fullscreenMon && host.wifiDev !== null && !host.stripBar && !host.v2
    property real bubR: (wifiBubbleArea.containsMouse ? (Ui.liquid ? 16 : 14.5) : (Ui.liquid ? 14 : 13)) * host.s
    // Tailles et positions en pixels entiers (le facteur 1,1 donnait des diamètres fractionnaires : contour flou ou crénelé).
    readonly property real discD: Math.round(bubR) * 2
    /** Au branchement du secteur, la bulle montre le pourcentage quelques secondes. */
    property bool flashBattery: false
    readonly property bool stretched: shown && (areaHovered || flashBattery)
    readonly property string label: {
        var pct = Battery.present ? Battery.pct + " %" : "";
        if (flashBattery) return "En charge · " + pct;
        var net = !host.wifiOn ? "Wi-Fi coupé" : (host.wifiActive ? (host.wifiActive.name || "Connecté") : "Hors ligne");
        return pct ? net + " · " + pct : net;
    }
    width: discD + (stretched ? Math.round(stretchText.width + 10 * host.s) : 0)
    Behavior on width { NumberAnimation { duration: Motion.standard; easing.type: Easing.OutCubic } }
    height: discD
    radius: height / 2
    z: width > discD ? 45 : 0
    Connections {
        target: Battery
        enabled: Battery.present
        function onChargingChanged() {
            if (Battery.charging) { wb.flashBattery = true; flashTimer.restart(); }
        }
    }
    Timer { id: flashTimer; interval: 3000; onTriggered: wb.flashBattery = false }
    Text {
        id: stretchText
        x: wb.discD - 1
        anchors.verticalCenter: parent.verticalCenter
        width: Math.min(implicitWidth, 200 * host.s)
        elide: Text.ElideRight
        text: wb.label
        color: Theme.cream
        font.family: Theme.font
        font.pixelSize: 11 * host.s
        font.weight: Font.DemiBold
        font.features: { "tnum": 1 }
        opacity: wb.stretched ? 1 : 0
        visible: wb.width > wb.discD + 4
        clip: true
        Behavior on opacity { NumberAnimation { duration: Motion.fast } }
    }
    x: Math.round(host.width + host.bubGap - (1 - pop) * (host.bubGap + discD * 0.85))
    /** Sortie de la pilule : 0 = fondue dedans, 1 = à sa place. */
    property real pop: shown ? 1 : 0
    Behavior on pop { NumberAnimation { duration: Motion.ms(560); easing.type: Easing.OutBack; easing.overshoot: 1.3 } }
    // Enfoncement au clic.
    property real press: wifiBubbleArea.pressed ? 0.86 : 1
    Behavior on press { NumberAnimation { duration: Motion.ms(160); easing.type: Easing.OutBack } }
    scale: (0.55 + 0.45 * Math.min(1, pop)) * press
    /** Ancrée au sommet (pas au centre vertical) : le pill grandit vers le
     *  bas quand l'île se déplie, donc un centrage vertical aurait fait
     *  glisser la bulle avec lui. Le décalage garde le même centre que sur
     *  le pill au repos (restH / 2), quelle que soit la taille de bubR. */
    anchors.top: parent.top
    anchors.topMargin: Math.round(host.restH / 2 - bubR)
    visible: opacity > 0.01
    opacity: (host ? host.osdFade : 1) * Math.max(0, Math.min(1, pop * 2))
    border.width: 1.5
    border.color: Ui.liquid ? "transparent" : Ui.edge
    GlassRim {}
    gradient: Gradient {
        GradientStop { position: 0.0; color: Ui.liquid ? Ui.glassTop : (Ui.flat ? (Qt.alpha(Theme.cardTop, Ui.material ? 1 : Ui.fillAlpha)) : (Qt.alpha(Theme.cardTop, Ui.material ? 1 : Ui.fillAlpha))) }
        GradientStop { position: 1.0; color: Ui.liquid ? Ui.glassBot : (Ui.flat ? (Qt.alpha(Theme.cardTop, Ui.material ? 1 : Ui.fillAlpha)) : (Qt.alpha(Theme.cardBot, Ui.material ? 1 : Ui.fillAlpha))) }
    }
    Behavior on bubR { NumberAnimation { duration: Motion.fast; easing.type: Motion.easeStandard } }

    WifiGlyph {
        anchors.verticalCenter: parent.verticalCenter
        anchors.horizontalCenter: parent.left
        anchors.horizontalCenterOffset: wb.discD / 2
        s: host.s * (Ui.liquid ? 1.18 : 1.08)
        level: host.wifiLevel
        on: host.wifiOn
        stroke: 1.7
    }

    MouseArea {
        id: wifiBubbleArea
        onPressed: (e) => { var p = mapToItem(ripple.parent, e.x, e.y); ripple.play(p.x, p.y); }
        anchors.fill: parent
        /**
         * Étendue à gauche exactement de l'écart pill-bulle (20 * host.s,
         * voir wifiBubble.x plus haut) : sans ça, le masque d'entrée déjà
         * étendu laisse pillHoverHandler voir le curseur traverser cet
         * écart avant d'atteindre le cercle de la bulle, donc
         * host.wifiHoverActive reste faux un instant et le pill gonfle en
         * mode hover le temps de cette frame. Faire coïncider la zone
         * cliquable avec l'écart fait basculer les deux ensemble à la
         * même frontière, ce qui règle la course.
         */
        anchors.margins: -host.bubGap
        enabled: wb.shown
        hoverEnabled: true
        acceptedButtons: Qt.LeftButton | Qt.RightButton
        cursorShape: Qt.PointingHandCursor
        onClicked: (e) => {
            if (e.button === Qt.RightButton) {
                if (typeof Networking !== "undefined" && Networking)
                    Networking.wifiEnabled = !Networking.wifiEnabled;
                return;
            }
            // Clic : la carte s'ouvre tout de suite, sans attendre le délai du survol.
            host.wifiCardOpen = true;
            host.setWifiCardView("wifi");
        }
    }

    // VPN actif : petit bouclier en bas à droite du disque.
    Rectangle {
        visible: Vpn.protonConnected
        x: Math.round(wb.bubR) * 2 - width + 1
        y: parent.height - height + 1
        width: 13 * host.s
        height: width
        radius: width / 2
        color: Ui.deepOn
        GlyphIcon {
            anchors.centerIn: parent
            width: 8 * host.s
            height: width
            forceMaterial: true
            name: "shield"
            color: Theme.cream
            stroke: 2.2
        }
    }

    BubbleRipple { id: ripple; anchors.fill: parent; radius: height / 2 }
}
