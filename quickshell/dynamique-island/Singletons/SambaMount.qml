pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io

// Version publique vide : même forme que l'originale (mêmes propriétés et fonctions), sans données ni logique.
Singleton {
    property string script: ""
    property bool mounting: false
    property bool allMounted: false
    property bool needsVpn: false
    function attempt() { return 0; }
}
