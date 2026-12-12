import QtQuick
import Quickshell
import Quickshell.Io
import "../Singletons"
import "../components"

// Version publique vide : même forme que l'originale (mêmes propriétés et fonctions), sans données ni logique.
SettingsSurface {
    property var stats: ({})
    property var st: null
    property var rss: null
    function load() { return 0; }
    function stateText(f) { return 0; }
}
