import QtQuick
import "../Singletons"

/**
 * Fond d'un champ de saisie des fenêtres de l'île (le TextInput se place dedans). Material : champ plein arrondi (14), contour d'accent de 2 px au focus.
 * Verre liquide (iOS) : champ creusé sombre (10), filet d'accent au focus. `focused` : le champ a le focus. `s` : échelle de la fenêtre.
 */
Rectangle {
    id: field

    property real s: 1
    property bool focused: false

    height: (Ui.material ? 38 : 34) * s
    radius: (Ui.material ? 14 : 10) * s
    color: Ui.field
    border.width: focused ? (Ui.material ? 2 : 1) * s : 0
    border.color: Qt.alpha(Theme.vermLit, Ui.material ? 0.9 : 0.7)
    Behavior on border.width { NumberAnimation { duration: Motion.fast } }
}
