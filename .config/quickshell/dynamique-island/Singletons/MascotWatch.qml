// Inactivité de la mascotte de l'île (components/Mascot.qml) : elle sort la tête après 45 s sans toucher au PC et s'endort à 2 min.
// Ce n'est qu'un décor : IdleMonitor (protocole ext-idle-notify) lit l'inactivité sans rien bloquer, et respecte les inhibiteurs
// (vidéo plein écran, présentation) : pas de mascotte pendant un film. Le verrouillage et l'extinction restent à hypridle.
// Essai sans attendre : Réglages › Apparence › Animations de l'île › « Voir », ou `ipc call dynamique-island mascot sleep|peek|off`.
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

    IdleMonitor { id: peekMon; enabled: root.enabled; timeout: 45; respectInhibitors: true }
    IdleMonitor { id: sleepMon; enabled: root.enabled; timeout: 120; respectInhibitors: true }

    readonly property bool peek: root.enabled && (root.force !== "" || peekMon.isIdle)
    readonly property bool sleepy: root.enabled && (root.force === "sleep" || sleepMon.isIdle)
    /** Vrai un instant après le retour de l'utilisateur : la mascotte sursaute avant de se cacher. */
    property bool startled: false
    readonly property bool present: peek || startled

    property bool _was: false
    onPeekChanged: {
        if (!peek && _was) { startled = true; startleTimer.restart(); }
        if (peek) startled = false;
        _was = peek;
    }
    Timer { id: startleTimer; interval: 1200; onTriggered: root.startled = false }

    function demo(kind) {
        root.force = kind;
        demoTimer.restart();
    }
    function clear() { root.force = ""; demoTimer.stop(); }
    Timer { id: demoTimer; interval: 14000; onTriggered: root.force = "" }
}
