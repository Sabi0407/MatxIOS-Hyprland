import QtQuick
import QtQuick.Effects
import "../Singletons"

/**
 * Bord de défilement : la liste s'estompe sous l'en-tête et au pied au lieu de se couper net. Verre liquide : les lignes
 * elles-mêmes s'effacent (une bande de couleur ferait une tache sombre sur le verre) ; Material : fondu de la surface.
 * À poser par-dessus un ListView/Flickable (même zone) : `flick` = l'élément qui défile,
 * `tone` = la couleur de fond derrière la liste (celle de la carte).
 */
Item {
    id: se

    property Item flick: null
    property color tone: Theme.cardTop
    property real fade: 16
    property real s: 1
    anchors.fill: flick
    enabled: false

    readonly property bool atTop: !flick || flick.contentY <= (flick.originY || 0) + 1
    readonly property bool atBottom: !flick || flick.contentY + flick.height >= flick.contentHeight + (flick.originY || 0) - 1
    /** Force du fondu de chaque bord, 0 → 1. */
    property real topT: atTop ? 0 : 1
    property real bottomT: atBottom ? 0 : 1
    Behavior on topT { NumberAnimation { duration: Motion.fast } }
    Behavior on bottomT { NumberAnimation { duration: Motion.fast } }

    // ── Verre liquide : masque posé sur la liste, seulement quand un bord est entamé
    Binding { target: se.flick; property: "layer.enabled"; value: Ui.liquid && (se.topT > 0 || se.bottomT > 0); when: se.flick !== null }
    Binding { target: se.flick; property: "layer.effect"; value: melt; when: se.flick !== null }
    Component {
        id: melt
        MultiEffect {
            autoPaddingEnabled: false
            maskEnabled: true
            maskSource: veil
            maskThresholdMin: 0.5
            maskSpreadAtMin: 1.0
        }
    }
    Item {
        id: veil
        anchors.fill: parent
        visible: false
        layer.enabled: Ui.liquid
        Rectangle {
            readonly property real cut: Math.min(0.5, se.fade * se.s / Math.max(1, height))
            anchors.fill: parent
            gradient: Gradient {
                GradientStop { position: 0.0; color: Qt.rgba(1, 1, 1, 1 - se.topT) }
                GradientStop { position: veil.children[0].cut; color: "white" }
                GradientStop { position: 1 - veil.children[0].cut; color: "white" }
                GradientStop { position: 1.0; color: Qt.rgba(1, 1, 1, 1 - se.bottomT) }
            }
        }
    }

    // ── Material : bande de la couleur du fond
    Rectangle {
        visible: !Ui.liquid
        anchors.top: parent.top
        anchors.left: parent.left
        anchors.right: parent.right
        height: se.fade * se.s
        opacity: se.topT
        gradient: Gradient {
            GradientStop { position: 0.0; color: Qt.alpha(se.tone, 0.95) }
            GradientStop { position: 1.0; color: Qt.alpha(se.tone, 0) }
        }
    }
    Rectangle {
        visible: !Ui.liquid
        anchors.bottom: parent.bottom
        anchors.left: parent.left
        anchors.right: parent.right
        height: se.fade * se.s
        opacity: se.bottomT
        gradient: Gradient {
            GradientStop { position: 0.0; color: Qt.alpha(se.tone, 0) }
            GradientStop { position: 1.0; color: Qt.alpha(se.tone, 0.95) }
        }
    }
}
