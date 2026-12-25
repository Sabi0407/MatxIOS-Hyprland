pragma ComponentBehavior: Bound

import QtQuick
import "../Singletons"

/**
 * Mini-segmented choice control. `options` is a list of `{ label, value }`; the
 * pill whose value equals `value` lights with a flame tint. Picking a pill emits
 * `picked(value)`; selection keys off the source value, never a child's effective
 * visibility. The host passes `s` for scale.
 */
Rectangle {
    id: seg

    property real s: 1
    /** Police système (fenêtres) plutôt que JetBrains (île). */
    property bool plain: false
    property var options: []
    property var value
    signal picked(var value)

    readonly property real pad: plain ? 3 : 1

    width: pills.implicitWidth + 2 * pad
    height: pills.implicitHeight + 2 * pad
    radius: plain ? height / 2 : 9 * seg.s
    // Fenêtres : conteneur en pilule (même hauteur et même bord droit que les boutons et menus de Réglages).
    color: plain ? (Ui.material ? Qt.alpha(Theme.cream, 0.07 * Ui.depthK) : Theme.frameBg) : "transparent"

    /** Incrémenté à chaque création d'une pastille : relance le calcul de la sélection glissante. */
    property int itemTick: 0
    readonly property int curIdx: {
        for (var i = 0; i < options.length; i++)
            if (options[i].value === seg.value) return i;
        return -1;
    }
    /** Pastille de sélection qui glisse d'un choix à l'autre. */
    Rectangle {
        readonly property var cur: seg.itemTick >= 0 && seg.curIdx >= 0 ? rep.itemAt(seg.curIdx) : null
        visible: cur !== null
        x: cur ? pills.x + cur.x : 0
        y: cur ? pills.y + cur.y : 0
        width: cur ? cur.width : 0
        height: cur ? cur.height : 0
        radius: 8 * seg.s
        color: seg.plain ? Ui.activeFill : Qt.alpha(Theme.onGlow, 0.16)
        Behavior on x { NumberAnimation { duration: Motion.glide; easing.type: Easing.OutCubic } }
        Behavior on width { NumberAnimation { duration: Motion.glide; easing.type: Easing.OutCubic } }
    }

    Row {
        id: pills
        anchors.centerIn: parent
        spacing: 2 * seg.s

        Repeater {
            id: rep
            onItemAdded: seg.itemTick++
            model: seg.options

            Rectangle {
                id: opt
                required property var modelData
                readonly property bool current: seg.value === modelData.value
                property bool hovered: false

                width: optLabel.implicitWidth + (seg.plain ? 24 : 10 * seg.s)
                height: seg.plain ? 24 : optLabel.implicitHeight + 10 * seg.s
                radius: seg.plain ? height / 2 : 8 * seg.s
                color: opt.current ? "transparent" : (opt.hovered ? Theme.frameBg : "transparent")
                Behavior on color { ColorAnimation { duration: Motion.fast } }

                Text {
                    id: optLabel
                    anchors.centerIn: parent
                    text: opt.modelData.label
                    color: opt.current ? (seg.plain ? Ui.activeText : Theme.cream) : Theme.subtle
                    font.family: seg.plain ? Theme.fontUi : Theme.font
                    font.pixelSize: (seg.plain ? 11 : 10) * seg.s
                    font.weight: Font.Bold
                    font.letterSpacing: 0.2 * seg.s
                }

                transform: PressScale { item: opt; pressed: optArea.pressed }
                MouseArea {
                    id: optArea
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onEntered: opt.hovered = true
                    onExited: opt.hovered = false
                    onClicked: seg.picked(opt.modelData.value)
                }
            }
        }
    }
}
