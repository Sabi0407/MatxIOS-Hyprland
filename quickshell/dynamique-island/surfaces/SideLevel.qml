// Volume, micro et luminosité sur le bord gauche : un curseur vertical, avec l'habit du style en cours.
//   Material      : façon Android (Material 3) sur une carte pleine, active en bas, vide, poignée en barre, vide, inactive en haut.
//   Verre liquide : piste de verre dans une carte de verre, remplissage teinté terminé par un bouton rond et clair.
pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Effects
import "../Singletons"
import "../components"

Item {
    id: side

    property real s: 1
    /** L'objet Osd de la capsule du haut : il décide quand montrer, et porte les valeurs. */
    required property var core
    property bool active: false
    readonly property bool hovered: hover.hovered || pad.pressed

    readonly property string kind: core.kind
    readonly property bool off: kind === "volume" ? core.muted : kind === "mic" ? core.micMuted : false
    readonly property real level: kind === "brightness" ? core.brightness : kind === "mic" ? core.micVolume : core.volume
    readonly property real shown: off ? 0 : Math.max(0, Math.min(1, level))
    readonly property bool warn: kind === "volume" && Casque.onHeadphones && core.volume > Casque.limit / 100 + 0.004

    function apply(v) {
        v = Math.max(0, Math.min(1, v));
        if (kind === "volume") core.setVolume(v);
        else if (kind === "mic") { if (core.source && core.source.audio) core.source.audio.volume = v; }
        else if (kind === "brightness") Devices.setBacklight(Math.max(1, v * 100));
    }

    width: 54 * s
    height: 238 * s

    // Piste : sa place dans la carte, et les mesures Material 3 (poignée plus large que la piste, petit vide de part et d'autre).
    readonly property real trackX: 9 * s
    readonly property real trackY: 32 * s
    readonly property real trackW: width - 2 * trackX
    readonly property real trackH: height - trackY - 10 * s
    readonly property real gap: 5 * s
    readonly property real handleH: (pad.pressed ? 3 : 5) * s
    // Niveau dessiné : poignée et remplissages glissent ensemble ; suivi direct pendant le glisser.
    property real pos: shown
    Behavior on pos { enabled: !pad.pressed; NumberAnimation { duration: Motion.ms(140); easing.type: Easing.OutCubic } }
    /** Milieu de la poignée, depuis le haut de la piste. */
    readonly property real hy: Math.max(handleH / 2, Math.min(trackH - handleH / 2, trackH * (1 - pos)))
    readonly property real lowH: Math.max(0, trackH - hy - handleH / 2 - gap)
    readonly property real highH: Math.max(0, hy - handleH / 2 - gap)

    // Accent du fond d'écran ; l'accent clair quand le conteneur primaire est trop sombre pour se voir sur la carte.
    readonly property color accent: (0.2126 * Ui.activeFill.r + 0.7152 * Ui.activeFill.g + 0.0722 * Ui.activeFill.b) < 0.15 ? Theme.vermLit : Ui.activeFill
    readonly property color fill: warn ? Theme.stateBad : off ? Theme.subtle : accent
    readonly property color inkOnFill: (0.2126 * fill.r + 0.7152 * fill.g + 0.0722 * fill.b) > 0.5 ? "#1c1c1e" : "white"

    // Verre liquide : piste plus fine au milieu de la carte, bouton rond qui la parcourt, icône dessous.
    readonly property bool glass: !Ui.material
    readonly property real glassW: 24 * s
    readonly property real glassH: height - trackY - 44 * s
    readonly property real knob: glassW + (pad.pressed ? 10 : 6) * s
    /** Centre du bouton, depuis le haut de la piste de verre. */
    readonly property real knobY: glassH - glassW / 2 - (glassH - glassW) * pos

    function fromY(y) {
        if (glass) apply((trackY + glassH - glassW / 2 - y) / (glassH - glassW));
        else apply(1 - (y - trackY) / trackH);
    }
    // La position est animée (et non une transformation) pour que la zone de clic suive.
    x: active ? 14 * s : -width - 8 * s
    Behavior on x {
        NumberAnimation {
            duration: Motion.ms(side.active ? 420 : 240)
            easing.type: side.active ? Easing.OutBack : Easing.InCubic
            easing.overshoot: 1.2
        }
    }
    opacity: active ? 1 : 0
    visible: opacity > 0.01
    Behavior on opacity { NumberAnimation { duration: Motion.ms(200) } }

    // Butée : la pilule s'allonge puis revient, comme le volume d'iOS au maximum.
    property real stretch: 0
    transform: Scale { origin.x: side.width / 2; origin.y: side.height / 2; xScale: 1 - side.stretch * 0.6; yScale: 1 + side.stretch }
    SequentialAnimation {
        id: bump
        NumberAnimation { target: side; property: "stretch"; to: 0.08; duration: Motion.ms(110); easing.type: Easing.OutCubic }
        NumberAnimation { target: side; property: "stretch"; to: 0; duration: Motion.ms(360); easing.type: Easing.OutBack; easing.overshoot: 3 }
    }
    Connections {
        target: side.core
        function onBumped() { if (side.active && !Flags.reduceMotion) bump.restart(); }
    }

    Rectangle {
        id: shell
        anchors.fill: parent
        radius: width * 0.42
        gradient: Gradient {
            GradientStop { position: 0.0; color: Ui.glassTop }
            GradientStop { position: 1.0; color: Ui.glassBot }
        }
        layer.enabled: true
        layer.effect: MultiEffect {
            shadowEnabled: true
            shadowColor: Qt.rgba(0, 0, 0, Theme.shadowOpacity)
            shadowBlur: 0.7
            shadowVerticalOffset: 3 * side.s
        }
        GlassRim { radius: shell.radius }
    }

    // ── Verre liquide
    Item {
        visible: side.glass
        x: Math.round((side.width - width) / 2)
        y: side.trackY
        width: side.glassW
        height: side.glassH

        Rectangle {
            anchors.fill: parent
            radius: width / 2
            color: Ui.trackColor
            border.width: 1
            border.color: Ui.tileEdge
        }
        Rectangle {
            y: Math.min(parent.height - width, side.knobY - width / 2)
            width: parent.width
            height: parent.height - y
            radius: width / 2
            color: side.warn ? Qt.alpha(Theme.stateBad, 0.9) : side.off ? Qt.alpha(Theme.cream, 0.30) : Qt.alpha(Ui.sliderFill, 0.85)
            border.width: 1
            border.color: side.off || side.warn ? "transparent" : Ui.tileOnEdge
        }
        Rectangle {
            width: side.knob; height: width; radius: width / 2
            x: (parent.width - width) / 2
            y: side.knobY - height / 2
            color: side.off ? Qt.alpha(Theme.cream, 0.7) : Theme.cream
            border.width: 1
            border.color: Qt.rgba(1, 1, 1, 0.55)
            Behavior on width { NumberAnimation { duration: Motion.fast } }
        }
    }

    // ── Material
    Item {
        visible: !side.glass
        x: side.trackX
        y: side.trackY
        width: side.trackW
        height: side.trackH

        // Partie inactive (haut) et son point de butée.
        Rectangle {
            width: parent.width
            height: side.highH
            visible: height > 2
            topLeftRadius: 13 * side.s; topRightRadius: 13 * side.s
            bottomLeftRadius: 4 * side.s; bottomRightRadius: 4 * side.s
            color: Ui.trackColor
            Rectangle {
                visible: parent.height > 16 * side.s
                width: 5 * side.s; height: width; radius: width / 2
                anchors.horizontalCenter: parent.horizontalCenter
                y: 6 * side.s
                color: side.fill
            }
        }
        // Poignée : barre plus large que la piste.
        Rectangle {
            x: -4 * side.s
            y: side.hy - side.handleH / 2
            width: parent.width + 8 * side.s
            height: side.handleH
            radius: height / 2
            color: side.fill
        }
        // Partie active (bas).
        Rectangle {
            y: parent.height - height
            width: parent.width
            height: side.lowH
            visible: height > 2
            topLeftRadius: 4 * side.s; topRightRadius: 4 * side.s
            bottomLeftRadius: 13 * side.s; bottomRightRadius: 13 * side.s
            color: side.fill
        }
    }

    Text {
        anchors.horizontalCenter: parent.horizontalCenter
        y: 11 * side.s
        text: Math.round(side.shown * 100)
        color: side.warn ? Theme.stateBad : Theme.cream
        font.family: Theme.font
        font.pixelSize: 11.5 * side.s
        font.weight: Font.DemiBold
        font.features: { "tnum": 1 }
    }

    HoverHandler { id: hover; enabled: side.active }

    MouseArea {
        id: pad
        anchors.fill: parent
        enabled: side.active
        cursorShape: Qt.PointingHandCursor
        onPressed: (mouse) => side.fromY(mouse.y)
        onPositionChanged: (mouse) => side.fromY(mouse.y)
        onWheel: (wheel) => side.core.nudge(wheel.angleDelta.y > 0 ? 1 : -1)
    }

    GlyphIcon {
        id: icon
        anchors.horizontalCenter: parent.horizontalCenter
        // Material : dans la partie active tant qu'elle est assez haute, sinon juste au-dessus de la poignée (comme Android).
        // Verre : sous la piste.
        readonly property bool inFill: !side.glass && side.lowH > 34 * side.s
        y: side.glass ? side.height - height - 13 * side.s
            : side.trackY + (inFill ? side.trackH - height - 10 * side.s : side.hy - side.handleH / 2 - side.gap - height - 8 * side.s)
        width: 20 * side.s
        height: 20 * side.s
        name: side.kind === "brightness" ? "sun"
            : side.kind === "mic" ? (side.core.micMuted ? "mic-off" : "mic")
            : side.core.muted ? "speaker-off" : Casque.onHeadphones ? "headphones" : (side.core.volume < 0.34 ? "speaker-low" : "speaker")
        color: inFill ? side.inkOnFill : Theme.cream
        stroke: 1.8

        MouseArea {
            anchors.fill: parent
            anchors.margins: -7 * side.s
            enabled: side.active && side.kind !== "brightness"
            cursorShape: Qt.PointingHandCursor
            onClicked: {
                if (side.kind === "volume") side.core.toggleMute();
                else if (side.core.source && side.core.source.audio) side.core.source.audio.muted = !side.core.micMuted;
            }
        }
    }
}
