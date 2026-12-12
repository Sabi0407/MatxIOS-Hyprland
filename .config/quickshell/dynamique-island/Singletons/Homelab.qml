pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io

// Version publique vide : même forme que l'originale (mêmes propriétés et fonctions), sans données ni logique.
Singleton {
    property string script: ""
    property string statusFile: ""
    property string logFile: ""
    property string state: ""
    property string access: ""
    property string line: ""
    property int done: 0
    property int total: 0
    property var ok: null
    property string summary: ""
    property var servers: []
    property var progress: []
    property string checkedTs: ""
    property string runTs: ""
    property var cleanLines: []
    property string cleanTotal: ""
    property string cleanTs: ""
    property bool cleanMode: false
    property bool windowOpen: false
    property bool running: false
    property bool checking: false
    property bool cleaning: false
    property bool busy: false
    property bool locked: false
    property bool known: false
    property var pkgLines: []
    property int pending: 0
    property int images: 0
    property var toUpdateNames: []
    property int toUpdate: 0
    property var rebootList: []
    property int toReboot: 0
    property var pve: ({})
    property int down: 0
    property var notUpToDateNames: null
    property bool starting: false
    property int staleMinutes: 0
    property var qml: null
    function openWindow() { return 0; }
    function closeWindow() { return 0; }
    function reboot() { return 0; }
    function check() { return 0; }
    function checkPending() { return 0; }
    function clean() { return 0; }
    function run(opts) { return 0; }
    function runPending() { return 0; }
    function autoTick() { return 0; }
    function checkIfStale(minutes) { return 0; }
    function reload() { return 0; }
}
