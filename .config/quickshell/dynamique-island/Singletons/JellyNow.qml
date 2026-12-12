pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io

// Version publique vide : même forme que l'originale (mêmes propriétés et fonctions), sans données ni logique.
Singleton {
    property bool active: false
    property string title: ""
    property string sub: ""
    property string art: ""
    property real len: 0
    property bool paused: false
    property real livePos: 0
    property real basePos: 0
    property real stamp: 0
    property bool wanted: false
    property bool keysFree: false
    property var pendingKey: []
    function sendKey(mods, key) { return 0; }
    function next() { return 0; }
    function prev() { return 0; }
    function stop() { return 0; }
    function toggle() { return 0; }
    function clear() { return 0; }
}
