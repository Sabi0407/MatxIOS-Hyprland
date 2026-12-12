pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io

// Version publique vide : même forme que l'originale (mêmes propriétés et fonctions), sans données ni logique.
Singleton {
    property bool known: false
    property bool ok: false
    property int total: 0
    property int up: 0
    property var down: []
    property var pending: []
    function open() { return 0; }
}
