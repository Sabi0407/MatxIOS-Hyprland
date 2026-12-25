import QtQuick
import Quickshell
import Quickshell.Io
import "../Singletons"

// Version publique vide : même forme que l'originale (mêmes propriétés et fonctions), sans données ni logique.
Column {
    property string tab: ""
    property string home: ""
    property bool keyMounted: false
    property string mountPoint: ""
    property real freeBytes: 0
    property int snapshots: 0
    property string hint: ""
    property bool obsMounted: false
    property bool obsLocked: false
    property real obsFree: 0
    property int obsSnaps: 0
    property string obsHint: ""
    function freqLabel(min) { return 0; }
    function runObsidian(args) { return 0; }
    function runBackup(args) { return 0; }
    function gb(b) { return 0; }
    function since(d) { return 0; }
}
