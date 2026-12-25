import QtQuick

// Version publique vide : même forme que l'originale (mêmes propriétés et fonctions), sans données ni logique.
Item {
    property real estSec: 0
    property bool active: false
    property real endMs: 0
    property int secs: 0
    property bool shown: false
    property bool lastMinute: false
    property string text: ""
    function sync() { return 0; }
}
