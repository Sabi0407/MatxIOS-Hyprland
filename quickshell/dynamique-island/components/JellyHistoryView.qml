import QtQuick
import Quickshell
import "../Singletons"

// Version publique vide : même forme que l'originale (mêmes propriétés et fonctions), sans données ni logique.
Column {
    property real s: 0
    property string tab: ""
    property int total: 0
    property int failedCount: 0
    property real maxListH: 0
    property real headH: 0
    property real rowH: 0
    property real gap: 0
    property real rowsH: 0
    property var rows: null
    function go(gb) { return 0; }
    function catName(c) { return 0; }
    function dayLabel(d) { return 0; }
    function queueRows() { return 0; }
    function historyRows() { return 0; }
    function failedRows() { return 0; }
}
