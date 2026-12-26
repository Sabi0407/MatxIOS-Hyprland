import QtQuick
import QtQuick.Effects

// Carte de l'écran de verrouillage, dans le style de l'île :
//  - Material : aplat tonal opaque, grands rayons, ombre douce, aucun reflet ;
//  - verre liquide : VRAI verre dépoli (le fond d'écran réel, flouté fort, sous la carte) + voile blanc,
//    reflet en haut, liseré spéculaire, ombre portée.
Item {
    id: card
    property bool glass: false
    property Item backdrop: null
    property real radius: 28
    property color flatColor: "#222"
    property color glassTint: Qt.rgba(1, 1, 1, 0.075)
    property real shadowStrength: 1
    /** Fin liseré en Material (transparent = aucun) : dessine le contour quand le fond est aussi sombre que la carte. */
    property color outline: "transparent"
    /** Sans carte : aucun matériau (ni aplat, ni verre, ni ombre, ni liseré) ; seul le contenu reste, posé sur le fond. */
    property bool bare: false
    default property alias content: inner.data
    property point origin: Qt.point(0, 0)

    function updateOrigin() { if (backdrop) origin = card.mapToItem(backdrop, 0, 0); }
    onWidthChanged: updateOrigin()
    onHeightChanged: updateOrigin()
    Component.onCompleted: updateOrigin()
    // Après l'animation d'apparition, la position réelle est connue : on recale le verre sur le fond.
    Timer { interval: 1000; running: card.glass; onTriggered: card.updateOrigin() }

    // Ombre portée : quelques couches translucides empilées (plus fiable qu'un flou d'ombre, sans bande ni rognage)
    Repeater {
        model: 5
        Rectangle {
            visible: !card.bare
            readonly property real g: (index + 1) * 5
            x: -g; y: -g + 8 + index * 2
            width: card.width + 2 * g; height: card.height + 2 * g
            radius: card.radius + g
            color: Qt.rgba(0, 0, 0, (card.glass ? 0.055 : 0.065) * card.shadowStrength)
        }
    }

    // Matériau
    Rectangle { anchors.fill: parent; radius: card.radius; color: card.flatColor; visible: !card.glass && !card.bare }
    ShaderEffectSource {
        id: snap
        visible: false
        sourceItem: card.backdrop
        sourceRect: Qt.rect(card.origin.x, card.origin.y, card.width, card.height)
    }
    Item { id: maskItem; anchors.fill: parent; visible: false; layer.enabled: true; Rectangle { anchors.fill: parent; radius: card.radius } }
    MultiEffect {
        anchors.fill: parent
        visible: card.glass && !card.bare && card.backdrop !== null
        source: snap
        autoPaddingEnabled: false
        blurEnabled: true; blur: 1.0; blurMax: 48
        brightness: 0.06; saturation: 0.35; contrast: -0.04
        maskEnabled: true; maskSource: maskItem
        maskThresholdMin: 0.5; maskSpreadAtMin: 1.0
    }
    Rectangle { anchors.fill: parent; radius: card.radius; color: card.glassTint; visible: card.glass && !card.bare }
    Rectangle {
        anchors.fill: parent; radius: card.radius; visible: card.glass && !card.bare
        gradient: Gradient {
            GradientStop { position: 0.0; color: "#2effffff" }
            GradientStop { position: 0.42; color: "#00ffffff" }
        }
    }
    Rim { anchors.fill: parent; radius: card.radius; visible: card.glass && !card.bare }
    Rectangle {
        anchors.fill: parent; radius: card.radius; color: "transparent"
        border.width: 1; border.color: card.outline
        visible: !card.glass && !card.bare && card.outline.a > 0
    }

    Item { id: inner; anchors.fill: parent }
}
