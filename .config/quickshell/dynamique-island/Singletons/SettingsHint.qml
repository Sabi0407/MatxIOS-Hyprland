pragma Singleton
import QtQuick

/**
 * Bande d'aide de la fenêtre Réglages : la ligne survolée y publie son explication (`info`),
 * la bande du bas l'affiche (comme pocket-dots). Sans survol, la bande montre les raccourcis.
 * set(ligne, texte) : texte vide = retirer, seulement si c'est cette ligne qui l'avait publiée.
 */
QtObject {
    id: root
    property var owner: null
    /** Valeurs d'origine des réglages de l'île (reglages-reset.py --defaults), chargées par ReglagesPanel : point « modifié » des lignes. */
    property var defaults: ({})
    property string text: ""
    function set(o, t) {
        if (t !== "") { root.owner = o; root.text = t; }
        else if (root.owner === o) { root.owner = null; root.text = ""; }
    }
}
