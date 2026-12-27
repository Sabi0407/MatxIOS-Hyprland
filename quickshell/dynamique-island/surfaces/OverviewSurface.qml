pragma ComponentBehavior: Bound

import QtQuick
import "../Singletons"
import "../components"

/**
 * Vue d'ensemble des bureaux, comme surface de l'île (Super+Alt+Espace) : elle sort de la pilule avec le même morphing
 * que le calendrier ou les notifications. Le contenu est WorkspaceOverview.qml ; les touches (chiffres, flèches, Entrée,
 * Suppr) sont gérées par IslandOverlay.qml via `ov`.
 */
PillSurface {
    id: root

    property alias ov: ovItem
    mTop: 0
    mLeft: 0
    mRight: 0
    mBottom: 0

    // Responsive : 880 px au maximum, mais jamais plus large que ~85 % de l'écran (petit écran, forte échelle) ni plus étroite que 420 px.
    // Les mini-écrans se calculent sur cette largeur ; la hauteur est plafonnée à ~70 % de l'écran (le reste défile).
    readonly property real maxW: Math.max(420 * s, Math.min(880 * s, Screen.width * 0.85 - 36 * s))
    readonly property real maxH: Math.max(260 * s, Math.min(580 * s, Screen.height * 0.7 - 32 * s))
    implicitWidth: Math.min(maxW, ovItem.naturalWidth)
    implicitHeight: Math.min(maxH, Math.max(200 * s, ovItem.naturalHeight))

    onActiveChanged: if (active) ovItem.refresh()

    WorkspaceOverview {
        id: ovItem
        anchors.fill: parent
        s: root.s
        maxW: root.maxW
        onRequestClose: root.requestClose()
    }
}
