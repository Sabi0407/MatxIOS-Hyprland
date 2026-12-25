pragma ComponentBehavior: Bound

import QtQuick
import "../Singletons"

/**
 * Onglet « Raccourcis » de Réglages › Applications et raccourcis (22/12/2026) : réunit les trois anciens onglets
 * Aide, Raccourcis et Multi-appuis. En haut, le choix « Essentiels » (la sélection commentée de ReglagesAide) ou
 * « Tous » (la liste complète et modifiable de ReglagesRaccourcis) ; en dessous, les raccourcis à plusieurs appuis.
 * Le choix est mémorisé entre deux ouvertures.
 */
Column {
    id: page

    property string tab: ""
    signal navigate(string id)

    width: parent ? parent.width : 0
    spacing: Ui.pageGap

    property bool tous: Ui.foldOf("raccourcis/tous", false)
    onTousChanged: Ui.setFold("raccourcis/tous", page.tous)

    ReglagesGroupe {
        SettingsRow {
            name: "Afficher"
            sub: page.tous ? "Tous les raccourcis, modifiables" : "Les raccourcis les plus utiles"
            icon: "keyboard"
            info: "Essentiels : les raccourcis à connaître, du plus utile au moins utile. Tous : la liste complète, où l'on peut changer une touche."
            last: true
            SettingsSeg {
                plain: true
                options: [{ label: "Essentiels", value: false }, { label: "Tous", value: true }]
                value: page.tous
                onPicked: (v) => page.tous = v
            }
        }
    }

    ReglagesAide {
        visible: !page.tous
        width: page.width
    }

    ReglagesRaccourcis {
        visible: page.tous
        width: page.width
        tab: "liste"
    }

    // Titre de partie (les blocs des multi-appuis ont déjà leurs propres titres).
    ReglagesTitre {
        width: page.width
        leftPadding: Ui.material ? 12 : 6
        topPadding: 6
        text: "Raccourcis à plusieurs appuis"
    }

    ReglagesMultiTap {
        width: page.width
    }
}
