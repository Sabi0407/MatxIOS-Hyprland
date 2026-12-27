import QtQuick
import "../Singletons"

// Version publique vide : même forme que l'originale (mêmes propriétés et fonctions), sans données ni logique.
Rectangle {
    property var host: null
    property var bubble: null
    property bool hoverOn: false
    property real fullW: 0
    property real fullH: 0
    property real sheenP: 0
}
