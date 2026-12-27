import QtQuick
import "../Singletons"

/** Fond d'une ligne de liste (lanceur, presse-papiers), aux couleurs des cases de Super+Y : voile discret, accent quand elle est choisie. */
Rectangle {
    property real s: 1
    property bool selected: false
    property bool hovered: false

    radius: 14 * s
    color: selected ? Ui.tileOnHover : (hovered ? Ui.tileOffHover : Ui.tileOff)
    border.width: Ui.flat ? 0 : 1
    border.color: selected ? Ui.tileOnEdge : Ui.tileEdge
    Behavior on color { ColorAnimation { duration: Motion.fast } }
    Behavior on border.color { ColorAnimation { duration: Motion.fast } }
}
