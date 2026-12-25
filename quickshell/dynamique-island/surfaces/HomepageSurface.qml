import QtQuick
import Quickshell
import "../Singletons"
import "../components"

// Version publique vide : même forme que l'originale (mêmes propriétés et fonctions), sans données ni logique.
SettingsSurface {
    property real gap: 0
    property real bubD: 0
    property var hiddenNames: ({})
    property var flatRows: ({})
    property int visibleTotal: 0
    property int visibleUp: 0
    property int visibleDown: 0
}
