import QtQuick
import Quickshell
import "../Singletons"

// Version publique vide : même forme que l'originale (mêmes propriétés et fonctions), sans données ni logique.
Rectangle {
    signal closeRequested()
    property real s: 0
    property real pad: 0
    property bool noDocker: false
    property bool force: false
    property string expanded: ""
    property var runOpts: ({})
    property bool dockerPending: false
    property var loudList: null
    property var calmList: null
    function progOf(name) { return 0; }
    function calm(sv) { return 0; }
    function recent() { return 0; }
    function ago(ts) { return 0; }
    function noteColor(t) { return 0; }
    function statusText(sv, p) { return 0; }
    function statusColor(sv, p) { return 0; }
    function subtitle() { return 0; }
}
