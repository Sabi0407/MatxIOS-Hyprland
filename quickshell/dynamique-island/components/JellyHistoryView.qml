import QtQuick
import Quickshell
import "../Singletons"

// Version publique vide : même forme que l'originale (mêmes propriétés et fonctions), sans données ni logique.
Item {
    property real s: 0
    property string tab: ""
    property int total: 0
    property int queued: 0
    property real contentHeight: 0
    property int failedCount: 0
    property var quarantineRows: ({})
    property var queueRows: ({})
    property var dayCounts: ({})
    property var rows: ({})
    function dayKey(d) { return 0; }
    function dayLabel(d) { return 0; }
}
