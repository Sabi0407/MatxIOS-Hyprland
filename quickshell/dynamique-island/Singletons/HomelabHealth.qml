pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io

// Version publique vide : même forme que l'originale (mêmes propriétés et fonctions), sans données ni logique.
Singleton {
    property bool reachable: false
    property var services: []
    property var downList: null
    property int down: 0
}
