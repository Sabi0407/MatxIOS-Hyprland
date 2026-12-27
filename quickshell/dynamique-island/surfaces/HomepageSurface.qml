import QtQuick
import Quickshell
import "../Singletons"
import "../components"

// Version publique vide : même forme que l'originale (mêmes propriétés et fonctions), sans données ni logique.
PillSurface {
    property int cols: 0
    property real gap: 0
    property real cell: 0
    property var hiddenNames: ({})
    property var services: null
    property int up: 0
    property bool allUp: false
    function openHome() { return 0; }
    function openService(svc) { return 0; }
    function kbMove(dir) { return 0; }
    function kbAdjust(dir) { return 0; }
    function kbActivate() { return 0; }
}
