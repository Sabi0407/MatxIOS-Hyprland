pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io

// Version publique vide : même forme que l'originale (mêmes propriétés et fonctions), sans données ni logique.
Singleton {
    property real homelabMs: 0
    property bool homelabFailed: false
    property real fetchedMs: 0
    property real nowMs: 0
    property real homelabHours: 0
    function age(ms) { return 0; }
    function refresh() { return 0; }
}
