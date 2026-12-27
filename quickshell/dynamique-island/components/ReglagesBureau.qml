pragma ComponentBehavior: Bound

import QtQuick
import "../Singletons"

/**
 * Sous-page « Écran externe » de Réglages › Écrans : échelle de l'île propre à l'écran externe (Flags.extUiScale) ; tant qu'on n'y
 * touche pas, l'écran externe reprend les réglages du portable. Sa marge du haut (Flags.extTopGap) n'a plus de ligne depuis le
 * 26/12/2026 : elle suit le portable, et « Comme le portable » annule aussi une marge réglée avant.
 */
Column {
    id: page

    property string tab: ""

    width: parent ? parent.width : 0
    spacing: Ui.pageGap

    readonly property string extName: Displays.external ? (Displays.external.description || Displays.external.name) : ""
    readonly property real scaleShown: Flags.extUiScale > 0 ? Flags.extUiScale : Flags.uiScale
    readonly property bool custom: Flags.extUiScale > 0 || Flags.extTopGap >= 0

    // ── DYNAMIC ISLAND ─────────────────────────────────────────────────
    ReglagesGroupe {
        title: "Dynamic Island · écran externe"
        note: page.extName.length > 0 ? ("Écran détecté : " + page.extName + ". Le portable garde ses réglages (Apparence).")
            : "Aucun écran externe branché : ces réglages s'appliqueront dès qu'il le sera."

        SettingsRow {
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
            info: "Reprend sur l'écran externe les mêmes réglages d'île que sur le portable."
            name: "Comme le portable"
            status: page.custom ? "" : "Déjà identique"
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
