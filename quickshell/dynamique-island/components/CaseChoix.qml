import QtQuick
import "../Singletons"

/** Petite case de choix : un texte centré, en accent quand il est choisi (`lit`). Limite de charge, Ne pas déranger, filtre de nuit. */
Case {
    id: tile

    property string label: ""

    height: 40 * s
    radius: 14 * s
    clickable: true

    Text {
        anchors.centerIn: parent
        width: Math.min(implicitWidth, tile.width - 16 * tile.s)
        elide: Text.ElideRight
        text: tile.label
        color: Theme.cream
        font.family: Theme.font
        font.pixelSize: 11.5 * tile.s
        font.weight: Font.DemiBold
        font.features: { "tnum": 1 }
    }
}
