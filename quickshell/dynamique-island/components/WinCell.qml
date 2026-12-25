import QtQuick
import "../Singletons"

/** Texte de cellule des listes des fenêtres de l'île (nom, taille…) : discret, chiffres alignés, tronqué à droite. `s` : échelle de la fenêtre. */
Text {
    id: root
    property real s: 1
    color: Theme.subtle
    font.family: Theme.fontUi
    font.pixelSize: 11 * root.s
    font.features: { "tnum": 1 }
    elide: Text.ElideRight
    verticalAlignment: Text.AlignVCenter
}
