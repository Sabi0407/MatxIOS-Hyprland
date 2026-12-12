import QtQuick
import "../Singletons"

/**
 * Curseur 0 à 1 de la fenêtre Réglages (volume…) : c'est ReglagesSlider en mode continu, avec l'ancienne interface
 * (`value` de 0 à 1, `moved(v)` à chaque changement, `warn` pour la couleur d'alerte) pour ne pas toucher aux pages.
 */
ReglagesSlider {
    id: cur

    property bool warn: false
    /** Le curseur va de 0 à 1 ; la valeur affichée = position × displayScale (ex. 1,5 pour un volume plafonné à 150 %). */
    property real displayScale: 1
    signal moved(real v)

    from: 0
    to: 1
    step: 0.01
    continuous: true
    trackWidth: 200
    accent: cur.warn ? Theme.stateBad : Theme.vermLit
    format: function (v) { return Math.round(v * cur.displayScale * 100) + " %"; }
    onCommitted: (v) => cur.moved(v)
}
