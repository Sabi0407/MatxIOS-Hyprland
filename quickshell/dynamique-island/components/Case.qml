import QtQuick
import "../Singletons"

/**
 * Case de l'île, la même que celles de Super+Y : voile discret au repos, teinte d'accent quand elle est choisie (`lit`), contour en
 * verre liquide seulement. `clickable` : survol, appui et signal `clicked()` ; ce qu'on pose dedans passe au-dessus.
 */
Rectangle {
    id: tile

    property real s: 1
    property bool lit: false
    property bool clickable: false
    readonly property bool hot: clickable && area.containsMouse
    signal clicked()
    /** La souris bouge sur la case (et non : la case arrive sous une souris immobile). */
    signal moved()

    radius: 16 * s
    color: lit ? Ui.tileOnHover : (hot ? Ui.tileOffHover : Ui.tileOff)
    border.width: Ui.flat ? 0 : 1
    border.color: lit ? Ui.tileOnEdge : Ui.tileEdge
    Behavior on color { ColorAnimation { duration: Motion.fast } }
    Behavior on border.color { ColorAnimation { duration: Motion.fast } }

    transform: PressScale { item: tile; depth: 0.04; pressed: area.pressed }
    MouseArea {
        id: area
        anchors.fill: parent
        enabled: tile.clickable
        hoverEnabled: tile.clickable
        cursorShape: tile.clickable ? Qt.PointingHandCursor : Qt.ArrowCursor
        onPositionChanged: tile.moved()
        onClicked: tile.clicked()
    }
}
