pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io

// Version publique vide : même forme que l'originale (mêmes propriétés et fonctions), sans données ni logique.
Singleton {
    property var sessions: []
    property int count: 0
    function ticksToPct(pos, run) { return 0; }
}
