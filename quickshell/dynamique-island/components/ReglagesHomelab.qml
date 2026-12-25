import QtQuick
import Quickshell
import Quickshell.Io
import "../Singletons"
import "../lib/format.js" as Fmt

// Version publique vide : même forme que l'originale (mêmes propriétés et fonctions), sans données ni logique.
Column {
    property string tab: ""
    property bool reachable: false
    property var services: []
    property double checkedAt: 0
    property int down: 0
    property var web: ({})
    function check() { return 0; }
    function ago(iso) { return 0; }
    function plural(n, one, many) { return 0; }
    function card(view) { return 0; }
}
