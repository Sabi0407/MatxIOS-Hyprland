import QtQuick
import "../Singletons"

/**
 * Dock masqué : sa forme en petit, sombre, comme l'île quand elle se masque, collée au bord de l'écran dans tous les styles
 * (un coin de moins arrondi côté coin d'écran). `side` : "center", "left" ou "right".
 */
Rectangle {
    property bool shown: true
    property string side: "center"
    readonly property bool floating: DockPins.floating
    height: shown && DockPins.handleVisible ? 10 : 0
    topLeftRadius: floating ? 5 : (side === "left" ? 0 : 10)
    topRightRadius: floating ? 5 : (side === "right" ? 0 : 10)
    bottomLeftRadius: floating ? 5 : 0
    bottomRightRadius: floating ? 5 : 0
    property color glassFill: DockPins.fill
    color: Ui.liquid ? glassFill : Qt.alpha(Theme.cardTop, DockPins.fillAlpha)
    // Même liseré que l'île (bordure fine, ou reflet du verre liquide) : la forme se voit aussi sur un fond sombre.
    // Aucun contour (demande du 12/12/2026), comme le dock.
    border.width: 0
    visible: height > 0.5
    Behavior on height { NumberAnimation { duration: Motion.fast; easing.type: Easing.OutCubic } }
}
