import QtQuick
import QtQuick.Effects
import "../Singletons"

/**
 * Horizontal capture-level fader for the recorder's audio rows and the
 * brightness/volume sliders: a thin matte track with a flame fill and a
 * round Material-style handle at the value — solid disc, soft elevation
 * shadow, and a translucent state-layer halo that blooms on hover/press.
 * Mirrors the mixer VFader look and contract (drag plus `step` for
 * scroll-wheel and arrow keys, 5% per notch) so the same focus and stepping
 * logic drives it. The host owns focus and feeds `focused`; `on` saturates
 * the fill, off dims it. Value is 0..1. A right-aligned percent readout
 * trails the track.
 */
Item {
    id: root

    property real s: 1
    property real value: 0.5
    property bool focused: false
    property bool on: true
    /** Réduit la présence du curseur (taille, ombre, halo) sans toucher au
     *  reste du fader : pensé pour les sliders volume/luminosité de la carte
     *  wifi, qui n'ont pas besoin d'un curseur aussi voyant que le fader
     *  micro du Recorder (celui-ci garde le rendu par défaut). */
    property bool subtle: false
    /** Couleur de la partie remplie et de la poignée (par défaut celle du thème ; la liste du volume par appli prend celle des curseurs du centre de contrôle). */
    property color fillColor: Ui.sliderFill
    /** Pastille de pourcentage au-dessus du pouce pendant le glisser. */
    property bool showBubble: true
    /** Alerte (volume casque au-dessus du seuil) : remplissage rouge. */
    property bool warn: false
    /** Faux : cache le pourcentage à droite (l'hôte affiche sa propre valeur, ex. une température en K). */
    property bool showReadout: true

    signal moved(real v)
    signal committed(real v)
    signal focusRequested()

    /** Vrai pendant tout le glisser (dragArea.pressed) — les hôtes qui
     *  peuvent se refermer tout seuls sur perte de survol (la carte wifi,
     *  via un Timer + HoverHandler) doivent s'en servir pour rester ouverts
     *  le temps du drag : un MouseArea avec preventStealing qui tient le
     *  grab exclusif peut faire louper des évènements de survol au
     *  HoverHandler du parent pendant ce temps (constaté : la carte se
     *  refermait en plein glisser, jusqu'au relâchement de la souris). */
    readonly property bool dragging: dragArea.pressed

    implicitHeight: 16 * s

    /**
     * Nudge the value by a signed percentage (e.g. +5 / -5), clamped to 0..100%,
     * emitting `moved` and `committed` so the captured level updates on each step.
     */
    function step(deltaPct) {
        const v = Math.max(0, Math.min(1, root.value + deltaPct / 100));
        root.moved(v);
        root.committed(v);
    }

    readonly property real clamped: Math.max(0, Math.min(1, value))

    Rectangle {
        id: track
        anchors.left: parent.left
        anchors.right: root.showReadout ? pct.left : parent.right
        anchors.rightMargin: root.showReadout ? 11 * root.s : 0
        anchors.verticalCenter: parent.verticalCenter
        // Material : piste épaisse en pilule, remplissage uni et poignée verticale (comme les curseurs de l'OSD).
        height: (Ui.bold ? (root.subtle ? 10 : 12) : (root.subtle ? 3 : 4)) * root.s
        radius: height / 2
        color: Ui.trackColor

        Rectangle {
            id: fill
            anchors.left: parent.left
            anchors.top: parent.top
            anchors.bottom: parent.bottom
            width: Ui.bold ? Math.max(0, parent.width * root.clamped - 6 * root.s) : parent.width * root.clamped
            radius: parent.radius
            color: root.warn ? Theme.stateBad : root.on ? root.fillColor : Theme.vermDim
            gradient: Ui.bold ? null : fillGrad
            Gradient {
                id: fillGrad
                orientation: Gradient.Horizontal
                GradientStop { position: 0.0; color: root.warn ? Qt.darker(Theme.stateBad, 1.5) : root.on ? Theme.vermBurn : Theme.vermDimDeep }
                GradientStop { position: 1.0; color: root.warn ? Theme.stateBad : root.on ? Theme.vermLit : Theme.vermDim }
            }
            Behavior on width { enabled: !dragArea.pressed; NumberAnimation { duration: Motion.fast } }
        }

        /** Halo/state-layer derrière le curseur : anneau translucide qui
         *  s'agrandit au survol et à la pression, façon Material 3. Purement
         *  décoratif (pas de hit-testing), c'est dragArea qui capte l'input. */
        Rectangle {
            id: halo
            anchors.centerIn: thumb
            width: Ui.bold ? 0 : (root.subtle
                ? (dragArea.pressed ? 22 : (dragArea.containsMouse ? 18 : 0))
                : (dragArea.pressed ? 30 : (dragArea.containsMouse ? 24 : 16))) * root.s
            height: width
            radius: width / 2
            color: Qt.alpha(root.on ? Theme.vermLit : Theme.tickRest, dragArea.pressed ? 0.22 : (dragArea.containsMouse ? 0.14 : 0))
            Behavior on width { NumberAnimation { duration: Motion.fast } }
            Behavior on color { ColorAnimation { duration: Motion.fast } }
        }

        Rectangle {
            id: thumb
            x: Math.max(0, Math.min(track.width - width, track.width * root.clamped - width / 2))
            anchors.verticalCenter: parent.verticalCenter
            width: Ui.liquid ? track.height + 6 * root.s : Ui.bold ? 4 * root.s : (root.subtle
                ? (dragArea.pressed ? 12 : (dragArea.containsMouse ? 11 : 9))
                : (dragArea.pressed ? 15 : 13)) * root.s
            height: Ui.liquid ? width : Ui.bold ? track.height + (dragArea.pressed ? 14 : 10) * root.s : width
            radius: width / 2
            color: Ui.liquid ? Theme.bright : (root.warn ? Theme.stateBad : root.on ? root.fillColor : Theme.tickRest)
            border.width: Ui.liquid ? 2 * root.s : 0
            border.color: Qt.alpha(root.warn ? Theme.stateBad : Theme.vermLit, 0.6)
            layer.enabled: true
            layer.effect: MultiEffect {
                shadowEnabled: Ui.liquid || (!Ui.bold && (!root.subtle || dragArea.containsMouse))
                shadowColor: Qt.rgba(0, 0, 0, root.subtle ? 0.3 : 0.45)
                shadowBlur: root.subtle ? 0.4 : 0.6
                shadowVerticalOffset: 1.2 * root.s
                shadowHorizontalOffset: 0
            }
            Behavior on width { NumberAnimation { duration: Motion.fast } }
            Behavior on x { enabled: !dragArea.pressed; NumberAnimation { duration: Motion.fast } }
        }

        MouseArea {
            id: dragArea
            anchors.fill: parent
            anchors.margins: -8 * root.s
            preventStealing: true
            enabled: root.on
            hoverEnabled: true
            function setFromX(mx) {
                const v = Math.max(0, Math.min(1, (mx + 8 * root.s) / track.width));
                root.moved(v);
            }
            onPressed: (e) => { root.focusRequested(); setFromX(e.x); }
            onPositionChanged: (e) => { if (pressed) setFromX(e.x); }
            onReleased: root.committed(root.value)
        }

        /** Pourcentage flottant au-dessus du curseur pendant le glisser : le
         *  "pct" fixe à droite de la piste reste lisible une fois relâché,
         *  mais pendant le drag l'œil suit le pouce, pas le bout de la
         *  piste — discret (petite pastille, même famille que les tooltips
         *  de cette DA), visible seulement le temps du geste. */
        Rectangle {
            id: dragBubble
            visible: opacity > 0.01
            opacity: dragArea.pressed && root.showBubble ? 1 : 0
            Behavior on opacity { NumberAnimation { duration: Motion.fast } }
            width: bubbleTxt.implicitWidth + 14 * root.s
            height: 20 * root.s
            radius: height / 2
            color: Theme.cardBot
            border.width: 1
            border.color: Theme.frameBorder
            x: Math.max(0, Math.min(track.width - width, thumb.x + thumb.width / 2 - width / 2))
            y: thumb.y - height - 8 * root.s
            z: 10

            Text {
                id: bubbleTxt
                anchors.centerIn: parent
                text: Math.round(root.clamped * 100) + "%"
                color: Theme.cream
                font.family: Theme.font
                font.pixelSize: 10 * root.s
                font.weight: Font.DemiBold
                font.features: { "tnum": 1 }
            }
        }
    }

    Text {
        id: pct
        visible: root.showReadout
        anchors.right: parent.right
        anchors.verticalCenter: parent.verticalCenter
        width: 32 * root.s
        horizontalAlignment: Text.AlignRight
        text: Math.round(root.clamped * 100) + "%"
        color: root.focused ? Theme.cream : Theme.subtle
        font.family: Theme.font
        font.pixelSize: 10 * root.s
        font.weight: Font.DemiBold
        font.features: { "tnum": 1 }
    }
}
