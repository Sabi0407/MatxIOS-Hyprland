// Inactivité de la mascotte de l'île (components/Mascot.qml, chauve-souris ou méduse) : elle sort après 2 min sans toucher au PC
// et s'endort à 3 min 30 (avant l'assombrissement d'hypridle à 4 min 15).
// Ce n'est qu'un décor : IdleMonitor (protocole ext-idle-notify) lit l'inactivité sans rien bloquer, et respecte les inhibiteurs
// (vidéo plein écran, présentation) : pas de mascotte pendant un film. Le verrouillage et l'extinction restent à hypridle.
// Essai sans attendre : Réglages › Apparence › Animations de l'île › « Voir », ou `ipc call dynamique-island mascot sleep|peek|off`.
// Réactions (22/12/2026), seulement quand elle est sortie : sursaut à une notification, pirouette quand la notification annonce
// qu'un travail est fini (« terminé », « prêt »…), air fatigué sous 15 % de batterie, danse sur la musique (et ne s'endort pas
// tant qu'elle joue). Essai : `ipc call dynamique-island mascot startle|joy`.
pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Wayland

Singleton {
    id: root

    /** Pour que shell.qml l'instancie au démarrage. */
    readonly property bool ready: true

    readonly property bool enabled: Flags.mascot && !Presentation.on && !Cours.active
    /** Essai forcé : "peek", "sleep" ou "" (inactivité réelle). */
    property string force: ""

    IdleMonitor { id: peekMon; enabled: root.enabled; timeout: 120; respectInhibitors: true }
    IdleMonitor { id: sleepMon; enabled: root.enabled; timeout: 210; respectInhibitors: true }

    readonly property bool peek: root.enabled && (root.force !== "" || peekMon.isIdle)
    /** Musique en cours : elle danse au lieu de s'endormir. */
    readonly property bool music: Players.playing
    readonly property bool sleepy: root.enabled && (root.force === "sleep" || (sleepMon.isIdle && !root.music))
    /** Batterie sous 15 % sans chargeur : elle a l'air fatiguée. */
    readonly property bool tired: Battery.present && !Battery.charging && Battery.pct <= 15

    /** Accessoire de saison : "noel" (1er-26 déc.), "fete" (27 déc.-2 janv.), "halloween" (24 oct.-1er nov.) ou "". */
    function hatFor(dt) {
        var md = (dt.getMonth() + 1) * 100 + dt.getDate();
        if (md >= 1227 || md <= 102) return "fete";
        if (md >= 1201) return "noel";
        if (md >= 1024 && md <= 1101) return "halloween";
        return "";
    }
    property string hatToday: root.hatFor(new Date())
    Timer { interval: 3600000; running: true; repeat: true; onTriggered: root.hatToday = root.hatFor(new Date()) }
    /** Essai : `ipc call dynamique-island mascot hat:noel|hat:fete|hat:halloween|hat:aucun|hat:` ("" = selon la date). */
    property string hatForce: ""
    readonly property string hat: root.hatForce !== "" ? (root.hatForce === "aucun" ? "" : root.hatForce)
        : (Flags.mascotHats ? root.hatToday : "")

    /** Dernière réaction ("startle" ou "joy") ; reactTick change à chaque fois, même pour deux réactions identiques. */
    property string react: ""
    property int reactTick: 0
    function poke(kind) {
        if (!root.present) return;
        root.react = kind;
        root.reactTick++;
    }
    Connections {
        target: Notifs
        function onArrivalChanged() {
            var l = Notifs.popups, n = l.length ? l[l.length - 1] : null;
            var txt = n ? ((n.summary || "") + " " + (n.body || "")) : "";
            root.poke(/termin|réussi|prêt|fini\b|complet|envoyé/i.test(txt) ? "joy" : "startle");
        }
    }
    /** Vrai un instant après le retour de l'utilisateur : la mascotte sursaute avant de se cacher. */
    property bool startled: false
    readonly property bool present: peek || startled

    property bool _was: false
    onPeekChanged: {
        if (!peek && _was) { startled = true; startleTimer.restart(); }
        if (peek) startled = false;
        if (!peek) root.walkWanted = false;
        _was = peek;
    }

    // ── Promenade (components/MascotWalker.qml) : envie de sortir de l'île après 25 s dehors ; restOk = île au repos par
    // écran (publié par shell.qml) ; walkScreens = écrans où elle se promène (la mascotte de l'île s'y cache).
    property bool walkWanted: false
    Timer {
        interval: 25000
        running: root.peek && root.force !== "sleep" && Flags.mascotWalk && !root.walkWanted
        onTriggered: root.walkWanted = true
    }
    Connections {
        target: Flags
        function onMascotWalkChanged() { if (!Flags.mascotWalk) root.walkWanted = false; }
    }
    property var restOk: ({})
    property var walkScreens: ({})
    function setRestOk(name, on) {
        if ((root.restOk[name] === true) === on) return;
        var o = Object.assign({}, root.restOk); o[name] = on; root.restOk = o;
    }
    function setWalk(name, on) {
        if ((root.walkScreens[name] === true) === on) return;
        var o = Object.assign({}, root.walkScreens); if (on) o[name] = true; else delete o[name]; root.walkScreens = o;
    }
    /** Diagnostic de la promenade, publié par chaque MascotWalker (bord trouvé, départ, en cours). */
    property var walkInfo: ({})
    function setWalkInfo(name, info) { var o = Object.assign({}, root.walkInfo); o[name] = info; root.walkInfo = o; }
    /** État complet, pour `ipc call dynamique-island mascotState`. */
    function stateText() {
        return JSON.stringify({ enabled: root.enabled, force: root.force, peek: root.peek, sleepy: root.sleepy, present: root.present,
            music: root.music, tired: root.tired, hat: root.hat, aquarium: root.aquarium, walkWanted: root.walkWanted, restOk: root.restOk,
            walkScreens: root.walkScreens, walkInfo: root.walkInfo });
    }
    // ── Aquarium (components/Aquarium.qml) : 3 min 35 sans toucher au PC, juste après l'endormissement de la mascotte,
    // jusqu'à l'extinction de l'écran par hypridle (4 min 30).
    IdleMonitor { id: aquaMon; enabled: root.enabled && Flags.mascotAquarium; timeout: 215; respectInhibitors: true }
    property bool aquaForce: false
    readonly property bool aquarium: root.enabled && Flags.mascotAquarium && (root.aquaForce || aquaMon.isIdle)
    /** Essai : 35 s d'aquarium tout de suite (le temps de voir passer les deux visiteurs). */
    function aquariumNow() { root.demo("peek"); root.aquaForce = true; aquaTimer.restart(); }
    Timer { id: aquaTimer; interval: 35000; onTriggered: root.aquaForce = false }

    /** Essai : sortir et partir en promenade tout de suite. */
    function walkNow() { root.demo("peek"); root.walkWanted = true; }
    Timer { id: startleTimer; interval: 1200; onTriggered: root.startled = false }

    function demo(kind) {
        root.force = kind;
        demoTimer.restart();
    }
    function clear() { root.force = ""; demoTimer.stop(); }
    Timer { id: demoTimer; interval: 14000; onTriggered: root.force = "" }
}
