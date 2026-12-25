import QtQuick
import QtQuick.Effects
import Quickshell
import Quickshell.Wayland
import Quickshell.Hyprland
import "../Singletons"

// Version publique vide : même forme que l'originale (mêmes propriétés et fonctions), sans données ni logique.
PanelWindow {
    property real sc: 0
    property bool original: false
    property string mode: ""
    property string home: ""
    property string island: ""
    property var hidden: null
    property var favs: null
    property var groups: ({})
    property int total: 0
    property int downCount: 0
    property bool flat: false
    property color bubOn: "transparent"
    property color bubHover: "transparent"
    property color okC: "transparent"
    property color badC: "transparent"
    property color badFill: "transparent"
    property color badFillHot: "transparent"
    property color icOn: "transparent"
    property color icOff: "transparent"
    property color lblOn: "transparent"
    property color lblOff: "transparent"
    property real gap: 0
    property int perRow: 0
    property real bubD: 0
    property var flatRows: ({})
    property var tabs: []
    property string tab: ""
    property var activeWorkspace: ({})
    property int windowsHere: 0
    property bool hiddenByWindows: false
    property bool fullscreenHere: false
    property real fillA: 0
    property color cardTop: "transparent"
    property color cardBot: "transparent"
    property color tileOff: "transparent"
    property color tileHot: "transparent"
    property color tileOnC: "transparent"
    property color edge: "transparent"
    property color tileEdge: "transparent"
    property color txt: "transparent"
    property color txtHot: "transparent"
    property color faintTxt: "transparent"
    property real tabH: 0
    property real maxTabH: 0
    property real areaH: 0
    property bool open: false
    property bool pinned: false
    property bool enabledPanel: false
    property bool recreating: false
    property bool dragging: false
    property real dragX: 0
    property real dragY: 0
    property real dragGX: 0
    property real dragGY: 0
    property real dragX0: 0
    property real dragY0: 0
    property bool shown: false
    property var ctx: null
    property real ctxX: 0
    property real ctxY: 0
    function jlist(s) { return 0; }
    function rang(i) { return 0; }
    function ensureTab() { return 0; }
    function directUrl(svc) { return 0; }
    function openUrl(url, alt) { return 0; }
    function copy(text) { return 0; }
    function toggleIn(key, name) { return 0; }
    function ipc(fn, args) { return 0; }
    function dropVideos(urls) { return 0; }
    function card(view) { return 0; }
    function pinHere() { return 0; }
    function dragBegin(area, m) { return 0; }
    function dragMove(area, m) { return 0; }
    function dragEnd() { return 0; }
}
