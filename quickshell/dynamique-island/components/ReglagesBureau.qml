pragma ComponentBehavior: Bound

import QtQuick
import "../Singletons"

/**
 * Onglet « Écran externe » de Réglages › Écrans : échelle et marge de l'île propres à l'écran externe (Flags.ext…) ; tant qu'on n'y
 * touche pas, l'écran externe reprend les réglages du portable (Apparence). Les secondes sont dans Apparence › Heure.
 */
Column {
    id: page

    property string tab: ""

    width: parent ? parent.width : 0
    spacing: Ui.pageGap

    readonly property string extName: Displays.external ? (Displays.external.description || Displays.external.name) : ""
    readonly property real scaleShown: Flags.extUiScale > 0 ? Flags.extUiScale : Flags.uiScale
    readonly property real gapShown: Flags.extTopGap >= 0 ? Flags.extTopGap : Flags.topGap
    readonly property bool custom: Flags.extUiScale > 0 || Flags.extTopGap >= 0

    // ── DYNAMIC ISLAND ─────────────────────────────────────────────────
    ReglagesGroupe {
        title: "Dynamic Island · écran externe"
        note: page.extName.length > 0 ? ("Écran détecté : " + page.extName + ". Le portable garde ses réglages (Apparence).")
            : "Aucun écran externe branché : ces réglages s'appliqueront dès qu'il le sera."

        SettingsRow {
            flag: "extUiScale"
            name: "Échelle"
            status: Flags.extUiScale > 0 ? "" : "Comme le portable"
            info: "Taille de l'île, du dock et des coins sur l'écran externe."
            icon: "scaling"
            ReglagesSlider {
                from: 0.8; to: 1.6; step: 0.05
                format: function (v) { return Math.round(v * 100) + " %"; }
                value: page.scaleShown
                onCommitted: (v) => Flags.extUiScale = v
            }
        }
        SettingsRow {
            flag: "extTopGap"
            name: "Marge du haut"
            status: Flags.extTopGap >= 0 ? "" : "Comme le portable"
            info: "Distance entre l'île et le bord de l'écran externe."
            icon: "arrow-down"
            ReglagesSlider {
                from: 0; to: 2; step: 0.25
                format: function (v) { return "×" + v.toFixed(2).replace(".", ","); }
                value: page.gapShown
                onCommitted: (v) => Flags.extTopGap = v
            }
        }
        SettingsRow {
            info: "Reprend sur l'écran externe les mêmes réglages d'île que sur le portable."
            name: "Comme le portable"
            status: page.custom ? "Rétablit l'échelle et la marge du portable" : "Déjà identique"
            icon: "refresh"
            last: true
            ReglagesBouton {
                label: "Rétablir"
                enabled: page.custom
                onClicked: { Flags.extUiScale = 0; Flags.extTopGap = -1; }
            }
        }
    }
}
