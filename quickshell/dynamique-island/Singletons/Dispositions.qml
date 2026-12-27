pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io

/**
 * Dispositions des fenêtres proposées par le sélecteur Super+Y (surfaces/DispositionSurface.qml). Le travail est fait par
 * Scripts/hypr/toggle-layout.sh : lecture (« etat ») à l'ouverture, application et mémoire par bureau au choix. La vue d'ensemble s'en sert aussi, pour n'importe quel bureau.
 */
Singleton {
    id: root

    readonly property string script: Quickshell.env("HOME") + "/.config/Scripts/hypr/toggle-layout.sh"

    /** panes : fenêtres du schéma, [x, y, largeur, hauteur] en fraction de l'écran (peut dépasser : le défilant sort du cadre). */
    readonly property var list: [
        { key: "lua:grille", glyph: "dispo-grille", label: "Cases égales",      about: "Toutes les fenêtres ont la même taille",
          panes: [[0, 0, 0.5, 0.5], [0.5, 0, 0.5, 0.5], [0, 0.5, 0.5, 0.5], [0.5, 0.5, 0.5, 0.5]] },
        { key: "dwindle",    glyph: "dispo-partage", label: "Partage",           about: "Chaque nouvelle fenêtre coupe l'espace en deux",
          panes: [[0, 0, 0.5, 1], [0.5, 0, 0.5, 0.5], [0.5, 0.5, 0.25, 0.5], [0.75, 0.5, 0.25, 0.5]] },
        { key: "master",     glyph: "dispo-principale", label: "Principale + pile", about: "Une grande fenêtre, les autres empilées à droite",
          panes: [[0, 0, 0.6, 1], [0.6, 0, 0.4, 0.334], [0.6, 0.333, 0.4, 0.334], [0.6, 0.666, 0.4, 0.334]] },
        { key: "scrolling",  glyph: "dispo-defilant", label: "Défilant",          about: "Des colonnes côte à côte, la vue glisse de l'une à l'autre",
          panes: [[-0.32, 0, 0.5, 1], [0.18, 0, 0.64, 1], [0.82, 0, 0.5, 1]] },
        { key: "monocle",    glyph: "dispo-monocle", label: "Une à la fois",     about: "Une seule fenêtre visible, Super+U passe à la suivante",
          panes: [[0, 0, 1, 1]] }
    ]

    /** Bureau concerné, sa disposition, et celle par défaut (Réglages › Fenêtres). */
    property int workspace: 0
    property string current: ""
    property string fallback: ""
    /** Case choisie dans le sélecteur. */
    property int index: 0

    /** Entrée d'une disposition, ou null si elle n'est pas dans la liste. */
    function itemOf(key) {
        for (var i = 0; i < root.list.length; i++)
            if (root.list[i].key === key) return root.list[i];
        return null;
    }
    /** Change la disposition d'un autre bureau sans y aller (vue d'ensemble). */
    function applyTo(key, ws) { Quickshell.execDetached([root.script, key, String(ws)]); }
    function indexOf(key) {
        for (var i = 0; i < root.list.length; i++)
            if (root.list[i].key === key) return i;
        return 0;
    }
    function refresh() { reader.running = true; }
    function move(dir) { root.index = (root.index + dir + root.list.length) % root.list.length; }
    function apply(i) {
        if (i < 0 || i >= root.list.length) return;
        root.index = i;
        root.current = root.list[i].key;
        Quickshell.execDetached([root.script, root.list[i].key]);
    }

    Process {
        id: reader
        command: [root.script, "etat"]
        stdout: StdioCollector {
            onStreamFinished: {
                var p = this.text.trim().split("\t");
                if (p.length < 3) return;
                root.workspace = parseInt(p[0]) || 0;
                root.current = p[1];
                root.fallback = p[2];
                root.index = root.indexOf(p[1]);
            }
        }
    }
}
