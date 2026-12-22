pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io

// Version publique vide : même forme que l'originale (mêmes propriétés et fonctions), sans données ni logique.
Singleton {
    property string stateDir: ""
    property string rsMatch: ""
    property string srcDir: ""
    property bool paused: false
    property var current: ({})
    property int queueCount: 0
    property var queue: []
    property real queueTotalGb: 0
    property var quarantine: []
    property var down: []
    property var history: []
    property bool active: false
    property real sessionStart: 0
    property int sessionCount: 0
    property real sessionBytes: 0
    property string sortMode: ""
    property string restoreScript: ""
    property var speedSamples: []
    property real speedNow: 0
    function catColor(cat) { return 0; }
    function reload() { return 0; }
    function pidOf() { return 0; }
    function reloadHistory() { return 0; }
    function clearHistory() { return 0; }
    function pause() { return 0; }
    function resume() { return 0; }
    function rescanNow() { return 0; }
    function skipCurrent() { return 0; }
    function cancelCurrent() { return 0; }
    function cancelFailed(name, cat) { return 0; }
    function removeQueued(path) { return 0; }
    function speedMBps(sp) { return 0; }
    function sendNext(path) { return 0; }
    function sortQueue(mode) { return 0; }
    function moveQueueUp(path) { return 0; }
    function moveQueueDown(path) { return 0; }
    function setAllPriority(prio) { return 0; }
    function setCurrentPriority(prio) { return 0; }
    function setEverythingPriority(prio) { return 0; }
    function retryFailed(name, cat) { return 0; }
}
