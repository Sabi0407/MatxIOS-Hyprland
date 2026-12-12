pragma ComponentBehavior: Bound

import QtQuick
import "../Singletons"

/**
 * Page de la fenêtre Réglages qui range plusieurs pages existantes en onglets : chaque onglet charge une autre page
 * (`comp`) et lui transmet son propre onglet interne (`tab`, ou le même identifiant si `pass: true`). Permet de regrouper
 * des pages (Maintenance, Fenêtres + Scratchpad, Verrouillage + Confidentialité) sans réécrire leur contenu.
 *
 * entries : { idOngletHôte: { comp: Component, tab: "ongletInterne" | pass: true } }
 */
Column {
    id: multi

    property string tab: ""
    property var catalog: []
    property var entries: ({})
    signal navigate(string id)

    width: parent ? parent.width : 0
    spacing: Ui.pageGap

    readonly property var entry: multi.entries[multi.tab] || multi.entries[Object.keys(multi.entries)[0]] || null
    readonly property string innerTab: entry ? (entry.pass ? multi.tab : (entry.tab || "")) : ""

    Loader {
        id: ld
        width: multi.width
        sourceComponent: multi.entry ? multi.entry.comp : null
        onLoaded: {
            if ("tab" in item) item.tab = Qt.binding(function () { return multi.innerTab; });
            if ("catalog" in item) item.catalog = Qt.binding(function () { return multi.catalog; });
            if (item.navigate) item.navigate.connect(multi.navigate);
        }
    }
}
