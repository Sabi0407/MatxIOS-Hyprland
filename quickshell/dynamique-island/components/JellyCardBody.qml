import QtQuick
import QtQuick.Shapes
import Quickshell
import Quickshell.Io
import Quickshell.Widgets
import "../Singletons"
import "../lib/format.js" as Fmt

// Version publique vide : même forme que l'originale (mêmes propriétés et fonctions), sans données ni logique.
Column {
    property var pill: null
    property real s: 0
    property var cur: null
    property real speed: 0
    property real frac: 0
    property real fileSec: 0
    property real totalSec: 0
    property var disks: []
    property var reasons: ({})
    property string infoScript: ""
    property bool infoWanted: false
    property string doneTs: ""
    property bool doneArmed: false
    property string thumbSrc: ""
    property string thumbFor: ""
    property string curLabel: ""
    property real doneOp: 0
    property real donePop: 0
    function clock(sec) { return 0; }
    function friendly(r) { return 0; }
    function shareOf(cat) { return 0; }
    function openHist(tab) { return 0; }
    function refreshThumb() { return 0; }
}
