pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Effects
import QtQuick.Shapes
import Quickshell
import Quickshell.Wayland
import Quickshell.Io
import Quickshell.Networking
import Quickshell.Bluetooth
import Quickshell.Hyprland
import Quickshell.Services.Pipewire
import Quickshell.Services.Mpris
import "../Singletons"

/** Sorti de Pill.qml (composant inline). `host` = l'île (Pill), donné par chaque utilisation : host: pill. */
Rectangle {
    property var host: null
    id: sliderTile
    property string glyph: ""
    property bool on: true
    property real value: 0
    /** Volume au casque au-dessus du seuil (Casque.limit) : rouge. */
    readonly property bool warn: glyph === "speaker" && Casque.onHeadphones && value > Casque.limit / 100 + 0.004
    signal moved(real v)
    /** Clic sur l'icône (haut-parleur : couper / rétablir le son). */
    signal iconClicked()
    /** Flèche à droite du titre (Son : volume des applis ; Écran : réglages). */
    signal chevronClicked()
    property bool chevron: false
    property bool chevronOpen: false
    /** Flèche atténuée (rien à déplier pour l'instant : aucune appli ne joue de son). */
    property bool chevronDim: false
    /** Posé par le Centre de contrôle : curseur vertical (1 colonne, 2 rangées ou plus). */
    property bool vertical: false
    readonly property bool dragging: vertical ? vArea.pressed : barArea.pressed
    /** Variante « pilule » (centre de contrôle) : la tuile EST la piste, sans titre ni cadre ; le % et la flèche n'apparaissent qu'au survol. */
    property bool pillStyle: false
    /** Texte et icônes posés sur le remplissage : comme sur une tuile active en Material (remplissage = couleur des tuiles), sombre sinon. */
    readonly property color onFillText: host.ccV2 ? Qt.rgba(0.04, 0.07, 0.065, 0.95) : ((Ui.material && !sliderTile.warn) ? Ui.tileOnText : Qt.rgba(0.05, 0.05, 0.06, 0.92))
    readonly property bool asPill: pillStyle && !vertical
    readonly property bool headed: showTitle && !asPill

    /** Titre au-dessus de la barre (« Son », « Écran »). */
    property string title: ""
    readonly property bool showTitle: title.length > 0
    /** Valeur voulue par l'utilisateur pendant le glisser (et ~0,4 s après) : la poignée suit la souris au pixel près au lieu
     *  de courir après la valeur relue sur le matériel (luminosité : udev, volume : PipeWire), qui arrive en retard. */
    property real dragValue: -1
    property bool instant: false
    readonly property bool holding: dragging || holdTimer.running
    readonly property real clamped: Math.max(0, Math.min(1, (holding && dragValue >= 0) ? dragValue : value))
    Timer { id: holdTimer; interval: 400 }
    function emitMoved(v) {
        var c = Math.max(0, Math.min(1, v));
        dragValue = c;
        holdTimer.restart();
        moved(c);
    }
    /** Hauteur imposée par le Centre de contrôle (0 = automatique). Sous 58 px la carte passe en version fine. */
    property real fixedH: 0
    readonly property bool slim: height < 58 * host.s
    /** Curseur étroit (centre de contrôle, 2 cases) : place réservée au titre seul. */
    readonly property bool narrow: width < 130 * host.s
    /** Marge latérale commune du titre, de la valeur et de la barre : l'icône (16 px au centre d'une pastille de 28 px)
     *  et le titre partagent le même bord gauche. */
    readonly property real inset: (slim ? 17 : 18) * host.s
    height: fixedH > 0 ? fixedH : (showTitle ? 68 : 48) * host.s
    radius: asPill ? height / 2 : Ui.shape(20) * host.s
    /** Verre neutre (pas de teinte pleine) : luminosité et volume sont presque toujours « actifs ». */
    // Material (22/12/2026) : rôle « surface_container_highest » + couche d'état M3 au survol, comme les tuiles.
    color: asPill ? "transparent" : (Ui.material ? Qt.tint(Dyn.surfaceContainerHighest, Ui.stateLayer(Theme.cream, sliderHover.hovered, false)) : host.ccV2 ? Qt.rgba(1, 1, 1, sliderHover.hovered ? 0.12 : 0.09) : (Ui.liquid ? (sliderHover.hovered ? Ui.tileOffHover : Ui.tileOff) : Ui.slab(sliderHover.hovered ? 0.75 : 0.55)))
    border.width: (Ui.flat || asPill) ? 0 : 1
    border.color: Ui.liquid ? Ui.tileEdge : Theme.frameBorder
    clip: true

    Behavior on color { ColorAnimation { duration: Motion.fast } }

    HoverHandler { id: sliderHover }

    Rectangle {
        anchors.top: parent.top
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.topMargin: 1
        anchors.leftMargin: 14 * host.s
        anchors.rightMargin: 14 * host.s
        height: 1
        visible: !sliderTile.asPill
        color: Ui.flat ? ("transparent") : (Theme.sheen)
    }

    // En-tête : titre à gauche, pourcentage et flèche à droite, sur une même ligne (même corps, même axe),
    // alignés sur l'icône de la barre à gauche et sur son bord à droite. Masqués quand le curseur est trop étroit.
    Item {
        id: sliderHead
        visible: sliderTile.headed && !sliderTile.vertical
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.leftMargin: sliderTile.inset
        anchors.rightMargin: sliderTile.inset
        anchors.top: parent.top
        anchors.topMargin: (sliderTile.slim ? 5 : 9) * host.s
        height: 16 * host.s
        Text {
            anchors.left: parent.left
            anchors.right: valueRow.visible ? valueRow.left : parent.right
            anchors.rightMargin: 8 * host.s
            anchors.verticalCenter: parent.verticalCenter
            elide: Text.ElideRight
            text: sliderTile.title
            color: Theme.cream
            font.family: Theme.font
            font.pixelSize: (host.ccV2 ? 11.5 : (sliderTile.slim ? 10 : 11)) * host.s
            font.weight: host.ccV2 ? Font.Bold : Font.DemiBold
        }
        Row {
            id: valueRow
            visible: !sliderTile.narrow
            anchors.right: parent.right
            anchors.verticalCenter: parent.verticalCenter
            spacing: 6 * host.s
            Text {
                anchors.verticalCenter: parent.verticalCenter
                text: Math.round(sliderTile.clamped * 100) + "%"
                color: sliderTile.warn ? Theme.stateBad : Qt.alpha(Theme.cream, host.ccV2 ? 0.95 : 0.7)
                font.family: Theme.font
                font.pixelSize: (host.ccV2 ? 11.5 : (sliderTile.slim ? 10 : 11)) * host.s
                font.weight: Font.DemiBold
                font.features: { "tnum": 1 }
            }
            GlyphIcon {
                visible: sliderTile.chevron
                anchors.verticalCenter: parent.verticalCenter
                width: 12 * host.s
                height: 12 * host.s
                name: "chevron-down"
                color: (chevArea.containsMouse || host.ccV2) ? Theme.cream : Theme.subtle
                stroke: 2
                rotation: sliderTile.chevronOpen ? 180 : -90
                Behavior on rotation { NumberAnimation { duration: Motion.fast; easing.type: Motion.easeStandard } }
                MouseArea {
                    id: chevArea
                    anchors.fill: parent
                    anchors.margins: -7 * host.s
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: sliderTile.chevronClicked()
                }
            }
        }
    }

    // Barre pleine : piste sombre, remplissage à l'accent, icône à gauche.
    Rectangle {
        id: bar
        visible: !sliderTile.vertical
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.leftMargin: sliderTile.asPill ? 0 : 12 * host.s
        anchors.rightMargin: sliderTile.asPill ? 0 : 12 * host.s
        // Placée par `y` et non par des ancres conditionnelles : à l'ouverture, deux ancres actives en même temps écrasaient
        // la hauteur, et la barre restait à 12 px dans une case de 40.
        y: sliderTile.headed ? parent.height - height - (sliderTile.slim ? 7 : 10) * host.s : (parent.height - height) / 2
        height: sliderTile.asPill ? sliderTile.height : (sliderTile.slim ? (host.ccV2 ? 21 : 18) : (Ui.bold ? 32 : 28)) * host.s
        /** Verre liquide : grosse barre arrondie façon centre de contrôle iOS (remplissage blanc, icône dedans, sans poignée),
         *  qui grossit à l'appui et s'étire un peu quand on tire au-delà d'un bout. */
        readonly property bool ios: Ui.liquid && sliderTile.asPill
        property real over: 0
        property real grip: ios && barArea.pressed ? 1.07 : 1
        Behavior on over { enabled: !barArea.pressed; NumberAnimation { duration: Motion.ms(420); easing.type: Easing.OutBack; easing.overshoot: 2.4 } }
        Behavior on grip { NumberAnimation { duration: Motion.ms(180); easing.type: Easing.OutBack } }
        transform: Scale {
            origin.x: bar.over >= 0 ? 0 : bar.width
            origin.y: bar.height / 2
            xScale: 1 + Math.abs(bar.over) / Math.max(1, bar.width)
            yScale: bar.grip - Math.abs(bar.over) / 110
        }
        radius: ios ? height * 0.42 : height / 2
        color: mat ? "transparent" : ios ? Qt.rgba(1, 1, 1, 0.16) : Qt.alpha(Theme.cream, host.ccV2 ? 0.26 : (sliderTile.asPill ? 0.14 : 0.12))
        clip: true

        /** Curseur Material 3 (pilule du centre de contrôle) : piste active, espace, poignée verticale, espace, piste
         *  inactive. Les pistes sont un peu moins hautes que la poignée, qui dépasse. */
        readonly property bool mat: Ui.material && sliderTile.asPill
        property real hw: (barArea.pressed ? 3 : 4) * host.s
        readonly property real hgap: 5 * host.s
        readonly property real trackH: mat ? height - 10 * host.s : height
        /** Course de la poignée : de « piste active = rond de l'icône » (0 %) au bord droit (100 %), linéaire. */
        readonly property real hMin: trackH + hgap + 2 * host.s
        readonly property real hMax: width - 2 * host.s
        property real hx: hMin + (hMax - hMin) * sliderTile.clamped
        Behavior on hx { enabled: !sliderTile.holding && !sliderTile.instant; NumberAnimation { duration: Motion.fast } }
        Behavior on hw { NumberAnimation { duration: Motion.fast } }

        // Piste inactive (après la poignée), Material seulement.
        Rectangle {
            visible: bar.mat && width > 3 * host.s
            x: bar.hx + bar.hw / 2 + bar.hgap
            width: bar.width - x
            height: bar.trackH
            anchors.verticalCenter: parent.verticalCenter
            radius: height / 2
            topLeftRadius: 3 * host.s
            bottomLeftRadius: 3 * host.s
            color: Qt.alpha(Theme.cream, 0.14)
        }
        Rectangle {
            id: fillRect
            height: bar.trackH
            anchors.verticalCenter: parent.verticalCenter
            width: bar.mat ? Math.max(height, bar.hx - bar.hw / 2 - bar.hgap) : Math.max(height, parent.width * sliderTile.clamped)
            radius: bar.ios ? bar.radius : height / 2
            // iOS : bord droit presque franc, arrondi seulement quand la barre est pleine.
            topRightRadius: bar.mat ? 3 * host.s : bar.ios ? (width >= bar.width - 1 ? bar.radius : 5 * host.s) : height / 2
            bottomRightRadius: topRightRadius
            color: sliderTile.warn ? Theme.stateBad : (sliderTile.on ? (bar.ios ? Qt.rgba(1, 1, 1, 0.90) : host.ccV2 ? Theme.vermLit : Ui.sliderFill) : Qt.alpha(Theme.cream, 0.32))
            Behavior on width { enabled: !sliderTile.holding && !sliderTile.instant && !bar.mat; NumberAnimation { duration: Motion.fast } }
            Behavior on color { ColorAnimation { duration: Motion.fast } }
        }
        // Poignée verticale (Material).
        Rectangle {
            visible: bar.mat
            x: bar.hx - bar.hw / 2
            width: bar.hw
            height: bar.height
            radius: width / 2
            color: fillRect.color
        }

        MouseArea {
            id: barArea
            anchors.fill: parent
            preventStealing: true
            cursorShape: Qt.PointingHandCursor
            function setFrom(x) {
                sliderTile.emitMoved(bar.mat ? (x - bar.hMin) / (bar.hMax - bar.hMin) : x / bar.width);
                // Au-delà d'un bout : étirement amorti, de plus en plus résistant.
                var d = x > bar.width ? x - bar.width : x < 0 ? x : 0;
                bar.over = bar.ios && !Flags.reduceMotion ? Math.sign(d) * Math.min(12 * host.s, Math.sqrt(Math.abs(d)) * 1.6 * host.s) : 0;
            }
            onReleased: bar.over = 0
            onCanceled: bar.over = 0
            onPressed: (m) => setFrom(m.x)
            onPositionChanged: (m) => { if (pressed) setFrom(m.x); }
            onWheel: (w) => sliderTile.emitMoved(sliderTile.clamped + (w.angleDelta.y > 0 ? 0.02 : -0.02))
        }

        Item {
            id: iconBox
            width: bar.mat ? bar.trackH : bar.height
            height: bar.height
            MouseArea {
                anchors.fill: parent
                enabled: sliderTile.glyph === "speaker" || sliderTile.glyph === "speaker-off"
                cursorShape: enabled ? Qt.PointingHandCursor : Qt.ArrowCursor
                onClicked: sliderTile.iconClicked()
            }
            GlyphIcon {
                anchors.centerIn: parent
                width: sliderTile.asPill ? Math.max(15 * host.s, Math.min(22 * host.s, sliderTile.height * 0.5)) : (sliderTile.slim ? 12 : (Ui.bold ? 19 : 16)) * host.s
                height: width
                name: sliderTile.glyph === "speaker" ? (sliderTile.value < 0.005 ? "speaker-off" : Casque.onHeadphones ? "headphones" : (sliderTile.value < 0.34 ? "speaker-low" : "speaker")) : sliderTile.glyph
                color: sliderTile.warn && bar.ios ? Theme.bright : (sliderTile.on && bar.ios) ? Qt.rgba(0.08, 0.08, 0.10, 0.88)
                    : (sliderTile.on || sliderTile.warn) ? sliderTile.onFillText : Theme.cream
                stroke: 1.9
            }
        }

        // Variante pilule : valeur et flèche seulement au survol (ou pendant le glisser).
        Row {
            id: pillExtras
            visible: sliderTile.asPill
            anchors.right: parent.right
            anchors.rightMargin: 16 * host.s
            anchors.verticalCenter: parent.verticalCenter
            spacing: 8 * host.s
            Text {
                anchors.verticalCenter: parent.verticalCenter
                opacity: (sliderHover.hovered || barArea.pressed) ? 1 : 0
                Behavior on opacity { NumberAnimation { duration: Motion.fast } }
                text: Math.round(sliderTile.clamped * 100) + "%"
                color: sliderTile.warn ? Theme.stateBad : ((sliderTile.clamped > 0.88 && !bar.mat) ? sliderTile.onFillText : Qt.alpha(Theme.cream, 0.85))
                font.family: Theme.font
                font.pixelSize: 12 * host.s
                font.weight: Font.DemiBold
                font.features: { "tnum": 1 }
            }
            GlyphIcon {
                visible: sliderTile.chevron
                anchors.verticalCenter: parent.verticalCenter
                width: 14 * host.s
                height: 14 * host.s
                name: "chevron-down"
                opacity: sliderTile.chevronDim ? 0.4 : 1
                color: (sliderTile.clamped > 0.94 && !bar.mat) ? Qt.rgba(0.05, 0.05, 0.06, 0.88) : (pillChevArea.containsMouse ? Theme.cream : Theme.subtle)
                stroke: 2
                rotation: sliderTile.chevronOpen ? 180 : -90
                Behavior on rotation { NumberAnimation { duration: Motion.fast; easing.type: Motion.easeStandard } }
                MouseArea {
                    id: pillChevArea
                    anchors.fill: parent
                    anchors.margins: -8 * host.s
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: sliderTile.chevronClicked()
                }
            }
        }
        // Liseré fin sur tout le contour, par-dessus le remplissage, comme les tuiles voisines.
        Rectangle {
            anchors.fill: parent
            radius: parent.radius
            color: "transparent"
            visible: Ui.liquid && sliderTile.asPill
            border.width: 1
            border.color: Ui.tileEdge
        }
    }

    // Version verticale : piste étroite, remplissage depuis le bas, icône en bas.
    Rectangle {
        id: vtrack
        visible: sliderTile.vertical
        anchors.fill: parent
        anchors.margins: 5 * host.s
        radius: width / 2
        color: Qt.alpha(Theme.cream, 0.12)
        clip: true
        Rectangle {
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.bottom: parent.bottom
            height: Math.max(width, parent.height * sliderTile.clamped)
            radius: width / 2
            color: sliderTile.warn ? Theme.stateBad : (sliderTile.on ? Ui.sliderFill : Qt.alpha(Theme.cream, 0.32))
            Behavior on height { enabled: !sliderTile.holding && !sliderTile.instant; NumberAnimation { duration: Motion.fast } }
            Behavior on color { ColorAnimation { duration: Motion.fast } }
        }
        MouseArea {
            id: vArea
            anchors.fill: parent
            preventStealing: true
            cursorShape: Qt.PointingHandCursor
            function setFrom(y) { sliderTile.emitMoved(1 - y / vtrack.height); }
            onPressed: (m) => setFrom(m.y)
            onPositionChanged: (m) => { if (pressed) setFrom(m.y); }
            onWheel: (w) => sliderTile.emitMoved(sliderTile.clamped + (w.angleDelta.y > 0 ? 0.02 : -0.02))
        }
        Item {
            anchors.horizontalCenter: parent.horizontalCenter
            anchors.bottom: parent.bottom
            width: vtrack.width
            height: vtrack.width
            MouseArea {
                anchors.fill: parent
                enabled: sliderTile.glyph === "speaker" || sliderTile.glyph === "speaker-off"
                cursorShape: enabled ? Qt.PointingHandCursor : Qt.ArrowCursor
                onClicked: sliderTile.iconClicked()
            }
            GlyphIcon {
                anchors.centerIn: parent
                width: 16 * host.s
                height: width
                name: sliderTile.glyph === "speaker" ? (sliderTile.value < 0.005 ? "speaker-off" : Casque.onHeadphones ? "headphones" : (sliderTile.value < 0.34 ? "speaker-low" : "speaker")) : sliderTile.glyph
                color: (sliderTile.on || sliderTile.warn) ? sliderTile.onFillText : Theme.cream
                stroke: 1.9
            }
        }
    }
}
