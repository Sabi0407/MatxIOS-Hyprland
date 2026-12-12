import QtQuick
import Quickshell
import "../Singletons"

// Version publique vide : même forme que l'originale (mêmes propriétés et fonctions), sans données ni logique.
Row {
    signal used()
    property real s: 0
    property var notif: null
    property var act: null
    property bool related: false
    property bool armed: false
}
