// Saisons et fêtes : de temps en temps (au démarrage puis toutes les deux heures, 45 s à chaque fois) une petite averse de saison
// traverse l'écran : neige à Noël, confettis au Nouvel an, braises à Halloween, feuilles à l'automne, pétales au printemps.
// Dessinée par WeatherFx (neige = shaders/snow.frag, le reste = shaders/season.frag). Rien pendant une présentation ni en mode cours.
// Interrupteur et essais : Réglages › Météo › Effets ; IPC : `ipc call dynamique-island seasonFx <noel|nouvelan|halloween|automne|printemps|stop>`.
pragma Singleton
import QtQuick
import Quickshell

Singleton {
    id: root

    /** Pour que shell.qml l'instancie au démarrage. */
    readonly property bool ready: true

    readonly property var names: ({
        "noel": "Noël", "nouvelan": "Nouvel an", "halloween": "Halloween", "automne": "Automne", "printemps": "Printemps"
    })

    /** Fête ou saison d'une date : "noel", "nouvelan", "halloween", "automne", "printemps" ou "" (été, fin d'hiver). */
    function kindFor(d) {
        var md = (d.getMonth() + 1) * 100 + d.getDate();
        if (md >= 1231 || md <= 101) return "nouvelan";
        if (md >= 1210 || md <= 106) return "noel";
        if (md >= 1025 && md <= 1101) return "halloween";
        if (md >= 922 && md <= 1209) return "automne";
        if (md >= 320 && md <= 620) return "printemps";
        return "";
    }

    property string today: root.kindFor(new Date())
    /** Averse en cours ("" = aucune). */
    property string fx: ""
    readonly property bool active: fx !== ""
    /** Vrai pendant un essai : il ne compte pas dans le rythme des averses. */
    property bool testing: false

    /** Valeur du paramètre `kind` de season.frag pour la saison en cours (la neige a son propre shader). */
    function shaderKind(k) { return ({ "automne": 0, "printemps": 1, "nouvelan": 2, "halloween": 3 })[k]; }

    function show(kind, sec, test) {
        if (!root.names[kind]) return;
        root.testing = !!test;
        root.fx = kind;
        hold.interval = sec * 1000;
        hold.restart();
    }
    function stop() { hold.stop(); root.fx = ""; root.testing = false; }
    function preview(kind) { if (kind === "stop") root.stop(); else root.show(kind, 12, true); }

    function maybe() {
        root.today = root.kindFor(new Date());
        if (!Flags.seasonFx || root.today === "" || root.active || Presentation.on || Cours.active) return;
        if (Date.now() - Flags.seasonLast < 2 * 3600 * 1000) return;
        Flags.seasonLast = Date.now();
        root.show(root.today, 45, false);
    }

    Timer { id: hold; onTriggered: root.stop() }
    // Première averse 25 s après le démarrage (jamais sur un redémarrage rapproché grâce à seasonLast), puis un contrôle toutes les 10 min.
    Timer { interval: 25000; running: true; onTriggered: root.maybe() }
    Timer { interval: 600000; running: true; repeat: true; onTriggered: root.maybe() }
    Connections {
        target: Flags
        function onSeasonFxChanged() { if (!Flags.seasonFx) root.stop(); }
    }
}
