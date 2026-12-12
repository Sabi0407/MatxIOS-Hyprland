pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io

// Version publique vide : même forme que l'originale (mêmes propriétés et fonctions), sans données ni logique.
Singleton {
    property string script: ""
    property var groups: []
    property bool surfaceOpen: false
    property bool panelOpen: false
    property bool watching: false
    property bool loaded: false
    property bool refreshing: false
    property int total: 0
    property int upCount: 0
    function isJellyfin(svc) { return 0; }
    function launchJellyfin() { return 0; }
    function refresh() { return 0; }
}
