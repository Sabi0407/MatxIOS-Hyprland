import QtQuick
import Quickshell
import Quickshell.Io
import "../Singletons"

// Version publique vide : même forme que l'originale (mêmes propriétés et fonctions), sans données ni logique.
Column {
    property var pill: null
    property real s: 0
    property var cur: null
    property real speed: 0
    property real fileSec: 0
    property real totalSec: 0
    property var disks: []
    property var reasons: ({})
    property string infoScript: ""
    function fmtGb(g) { return 0; }
    function fmtBytes(b) { return 0; }
    function clock(sec) { return 0; }
    function friendly(r) { return 0; }
    function shareOf(cat) { return 0; }
    function openHist(tab) { return 0; }
}
