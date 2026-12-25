pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io

/**
 * 灯 Night-light controller over hyprsunset, the Hyprland blue-light filter.
 * Off and On push straight to the running daemon over its IPC, so the screen
 * warms or clears at once with no service flicker. Scheduled mode writes a
 * two-profile hyprsunset.conf and restarts the service, handing the clock to the
 * daemon so the tint flips at the set times on its own and survives a logout.
 * The mode, warmth and the two times all live in Flags, so the pill and a fresh
 * login restore the same state. The service is enabled once at install, which is
 * why nothing here ever starts it; it is already up under the graphical session.
 */
Singleton {
    id: root

    // hyprsunset ne lit pas Config.hyprPath (dossier du projet Quickshell) : le
    // binaire packagé (systemd, sans --config) cherche son conf au chemin par
    // defaut de Hyprutils::Path::findConfig, verifie ici comme etant bien
    // ~/.config/hypr/hyprsunset.conf, pas le dossier de l'ile.
    readonly property string confPath: (Quickshell.env("XDG_CONFIG_HOME") || (Quickshell.env("HOME") + "/.config")) + "/hypr/hyprsunset.conf"
    property bool available: false
    property string pendingMode: ""

    function clampTemp(t) {
        return Math.max(2200, Math.min(6000, Math.round(t)));
    }

    function nowMin() {
        var d = clock.date;
        return d.getHours() * 60 + d.getMinutes();
    }

    /** True while the clock sits inside the on→off window, with the wrap past midnight handled. */
    function windowOpen() {
        var on = Flags.nightLightOnMin;
        var off = Flags.nightLightOffMin;
        var n = root.nowMin();
        return on <= off ? (n >= on && n < off) : (n >= on || n < off);
    }

    function hhmm(min) {
        var h = Math.floor(min / 60);
        var m = min % 60;
        return h + ":" + (m < 10 ? "0" + m : m);
    }

    /** hyprsunset.conf for the current Flags. Off and On are one all-day profile, Scheduled is two. */
    function buildConf() {
        var out = "max-gamma = 150\n\n";
        if (Flags.nightLightMode === "scheduled") {
            out += "profile {\n    time = " + root.hhmm(Flags.nightLightOnMin)
                + "\n    temperature = " + root.clampTemp(Flags.nightLightTemp) + "\n}\n\n"
                + "profile {\n    time = " + root.hhmm(Flags.nightLightOffMin)
                + "\n    identity = true\n}\n";
        } else if (Flags.nightLightMode === "on") {
            out += "profile {\n    time = 0:00\n    temperature = "
                + root.clampTemp(Flags.nightLightTemp) + "\n}\n";
        } else {
            out += "profile {\n    time = 0:00\n    identity = true\n}\n";
        }
        return out;
    }

    /** Filtre censé être actif à l'instant : mode « on », ou mode programmé
     *  dans la plage horaire. Réévalué à chaque minute (clock) et à chaque
     *  changement de réglage. */
    readonly property bool schedWarm: !!(Flags.nightLightMode === "on"
        || (Flags.nightLightMode === "scheduled" && root.windowOpen()))
    /** Bascule manuelle (clic sur la lune) : prime sur la programmation jusqu'à son prochain changement d'état. Elle est
     *  MÉMORISÉE (Flags.nightLightOverride / nightLightOverrideUntil) : sans cela, chaque redémarrage de l'île la perdait et
     *  la programmation rallumait le filtre que tu venais d'éteindre. */
    readonly property bool ovrActive: Flags.nightLightOverride !== "" && clock.date.getTime() < Flags.nightLightOverrideUntil
    /** Mode cours : filtre de nuit coupé tant que le mode dure (réglages et horaires intacts, ils reprennent à la sortie). */
    readonly property bool coursOff: Cours.active
    readonly property bool warmNow: coursOff ? false : (ovrActive ? Flags.nightLightOverride === "on" : schedWarm)
    onCoursOffChanged: if (root.settled) { root.pushLive(); root.verifyLater(); }

    /** Prochain changement d'état de la programmation (ms) ; très loin si le filtre n'est pas programmé. */
    function nextBoundaryMs() {
        if (Flags.nightLightMode !== "scheduled")
            return Date.now() + 3.15e11;
        var now = new Date(), best = Infinity;
        [Flags.nightLightOnMin, Flags.nightLightOffMin].forEach(function (m) {
            var d = new Date(now.getFullYear(), now.getMonth(), now.getDate(), Math.floor(m / 60), m % 60, 0, 0);
            if (d.getTime() <= now.getTime()) d = new Date(d.getTime() + 86400000);
            best = Math.min(best, d.getTime());
        });
        return best;
    }
    function clearOverride() {
        if (Flags.nightLightOverride !== "") Flags.nightLightOverride = "";
    }
    /** Allume / éteint le filtre tout de suite, sans toucher au mode ni aux horaires. Rebasculer vers l'état de la programmation
     *  supprime la bascule manuelle (on suit de nouveau l'horaire). */
    function toggleNow() {
        // Mode cours : le filtre de nuit n'existe pas (aucune commande ne doit le rallumer).
        if (Cours.active) return;
        var target = !root.warmNow;
        if (target === root.schedWarm) {
            root.clearOverride();
        } else {
            Flags.nightLightOverride = target ? "on" : "off";
            Flags.nightLightOverrideUntil = root.nextBoundaryMs();
        }
        root.pushLive();
        root.verifyLater();
    }

    /** Vérifie que le démon applique bien l'état voulu, et repousse jusqu'à 3 fois sinon (il peut avoir été redémarré, ou
     *  avoir rejoué son profil horaire). Appelée après chaque action, au début / à la fin de la plage programmée, à la sortie
     *  de veille et toutes les 5 min (voir le tour de 20 s plus bas).
     *  Lecture de l'état : `hyprctl hyprsunset temperature` donne la température appliquée, MAIS après `identity` le démon
     *  garde l'ancienne valeur (et `temperature 6000` n'est PAS neutre : léger voile chaud). On compare donc :
     *   - filtre voulu allumé : la température lue doit valoir la cible ;
     *   - filtre voulu éteint : la valeur lue doit rester celle relevée juste après notre dernier `identity` (offBaseline) ;
     *   - le numéro de processus de hyprsunset a changé (service redémarré) : on repousse l'état sans discuter. */
    property int verifyTries: 0
    property int offBaseline: -1
    property int lastPid: 0
    function verifyLater() {
        root.verifyTries = 0;
        verifyTimer.restart();
    }
    Timer {
        id: verifyTimer
        interval: 700
        onTriggered: if (root.available && !tempRead.running) tempRead.running = true
    }
    Process {
        id: tempRead
        command: ["sh", "-c", "pgrep -xo hyprsunset; hyprctl hyprsunset temperature"]
        stdout: StdioCollector {
            onStreamFinished: {
                var lines = this.text.trim().split("\n");
                var pid = parseInt(lines[0]);
                var cur = parseInt(lines[1]);
                var restarted = !isNaN(pid) && root.lastPid > 0 && pid !== root.lastPid;
                if (!isNaN(pid)) root.lastPid = pid;
                var bad = restarted;
                if (!restarted && !isNaN(cur)) {
                    if (root.warmNow) {
                        bad = cur !== root.clampTemp(Flags.nightLightTemp);
                    } else if (root.offBaseline < 0) {
                        root.offBaseline = cur;
                    } else {
                        bad = cur !== root.offBaseline;
                    }
                }
                if (bad && root.verifyTries < 3) {
                    root.verifyTries++;
                    root.pushLive();
                    verifyTimer.restart();
                }
            }
        }
    }
    /** La bascule manuelle périmée (prochain changement passé) est effacée. */
    Timer {
        interval: 60000
        running: true
        repeat: true
        onTriggered: if (Flags.nightLightOverride !== "" && !root.ovrActive) root.clearOverride()
    }

    /** Une notification quand le filtre s'allume ou s'éteint, à la main
     *  comme à l'heure programmée (le changement d'intensité n'en envoie pas). */
    onWarmNowChanged: {
        if (!root.settled) return;
        root.notify(
            warmNow ? "Filtre de nuit activé" : "Filtre de nuit désactivé",
            warmNow ? ("Écran teinté à " + root.clampTemp(Flags.nightLightTemp) + " K.") : "Couleurs normales rétablies.");
        // Début / fin de la plage programmée : hyprsunset bascule seul ; on vérifie 5 s après qu'il l'a bien fait.
        boundaryCheck.restart();
    }
    Timer { id: boundaryCheck; interval: 5000; onTriggered: root.verifyLater() }

    /** Pas de notification au démarrage de l'île : l'état initial n'est pas
     *  un changement. */
    property bool settled: false
    Timer { running: true; interval: 3000; onTriggered: root.settled = true }

    /** The IPC command the current mode and clock resolve to. */
    function desiredCmd() {
        var warm = root.warmNow;
        return warm
            ? ["hyprctl", "hyprsunset", "temperature", String(root.clampTemp(Flags.nightLightTemp))]
            : ["hyprctl", "hyprsunset", "identity"];
    }

    /**
     * Pushes the resolved state to the live daemon at once. A scrub tick that
     * lands while the prior hyprctl is still running is folded into the trailing
     * re-push in the process exit handler, so the final value always arrives.
     */
    function pushLive() {
        root.offBaseline = -1;
        if (ipc.running)
            return;
        if (!root.available) {
            ipc.command = root.desiredCmd();
            return;
        }
        ipc.command = root.desiredCmd();
        ipc.running = true;
    }

    property bool pendingRestart: false

    /**
     * Persists conf for the next login and pushes live now. The live colour
     * always updates at once via pushLive(); the conf write (and the daemon
     * restart it may need) is debounced on confTimer instead, long enough
     * that a natural run of schedule-editor clicks — a click every second or
     * so while dialing in a time — collapses into one restart instead of one
     * per click. Short debounces here are what caused the real bug: each
     * click restarted the systemd unit, and five or so of those within
     * systemd's default 10s/5-start window tripped start-limit-hit, silently
     * killing hyprsunset until `systemctl reset-failed` — from the outside
     * indistinguishable from "clicking does nothing". saveNow() below flushes
     * immediately for the explicit "done editing" moment instead of waiting.
     */
    function commit(restart) {
        if (restart)
            root.pendingRestart = true;
        confTimer.restart();
        root.pushLive();
    }

    /** Conf write + optional restart, shared by the debounced timer and the
     *  immediate flush below so both paths do the exact same thing. */
    function flushConf() {
        writer.setText(root.buildConf());
        if (root.pendingRestart) {
            root.pendingRestart = false;
            restartProc.running = true;
        }
    }


    function notify(summary, body) {
        Quickshell.execDetached(["notify-send", "-a", "Filtre de nuit", "-i", "weather-clear-night-symbolic", summary, body]);
    }

    /**
     * Re-arm is needed whenever scheduled sits on either side of the change, so
     * the daemon never holds stale profiles that would override the new choice at
     * the next clock boundary. Pure off↔on rides the IPC push alone, since its
     * conf is a single all-day profile that only fires at 0:00.
     */
    function setMode(m) {
        if (m !== "off") {
            root.pendingMode = m;
            availProc.running = true;
            return;
        }
        root.pendingMode = "";
        var was = Flags.nightLightMode;
        Flags.nightLightMode = m;
        root.commit(was === "scheduled" || m === "scheduled");
    }

    function applyMode(m) {
        root.clearOverride();
        var was = Flags.nightLightMode;
        Flags.nightLightMode = m;
        root.commit(was === "scheduled" || m === "scheduled");
    }

    function setTemp(t) {
        Flags.nightLightTemp = root.clampTemp(t);
        root.commit(Flags.nightLightMode === "scheduled");
    }

    function setOnMin(v) {
        root.clearOverride();
        Flags.nightLightOnMin = v;
        root.commit(Flags.nightLightMode === "scheduled");
    }

    function setOffMin(v) {
        root.clearOverride();
        Flags.nightLightOffMin = v;
        root.commit(Flags.nightLightMode === "scheduled");
    }

    SystemClock {
        id: clock
        precision: SystemClock.Minutes
    }

    FileView {
        id: writer
        path: root.confPath
        atomicWrites: true
        printErrors: false
    }

    Process {
        id: ipc
        command: []
        onExited: {
            var want = root.desiredCmd();
            if (want.join(" ") !== ipc.command.join(" ")) {
                ipc.command = want;
                ipc.running = true;
            }
        }
    }

    /** Debounced conf write, then a re-arm restart when a scheduled change
     *  asked for one. 4s, not 250ms: long enough that a realistic burst of
     *  schedule-editor clicks (see commit() above) coalesces into one restart
     *  instead of tripping systemd's start-limit-hit. saveNow() bypasses this
     *  wait entirely for the explicit "close the editor" moment. */
    Timer {
        id: confTimer
        interval: 4000
        onTriggered: root.flushConf()
    }

    /**
     * Filet de securite : hyprsunset gere ses transitions via son propre
     * timer interne une fois le conf charge ("hand the clock to the
     * daemon"), mais ce timer ne semble pas toujours se rattraper apres
     * une veille (le process ne sait pas forcement qu'il a ete suspendu) —
     * constate en usage reel : le filtre restait au mauvais reglage apres
     * un reveil ou un redemarrage, alors que l'heure programmee etait deja
     * depassee. Plutot que de compter sur la fiabilite du demon externe,
     * on revient reguierement verifier nous-memes ce que desiredCmd() dit
     * que l'etat DEVRAIT etre a l'instant present, et on le repousse — un
     * appel hyprctl sans effet si c'est deja bon, donc sans cout reel.
     */
    /* Vérification (sh + pgrep + hyprctl) seulement au besoin (24/12/2026 ; avant : un tour de 20 s qui repérait la veille) :
     *  - sortie de veille : signal resumed() de Singletons/Veille.qml (logind) → vérification tout de suite (le cas réel ci-dessus) ;
     *  - toutes les 5 min par sécurité (hyprsunset redémarré par systemd, etc.) ;
     *  - tant que hyprsunset n'est pas joignable : nouvel essai toutes les 20 s ;
     *  - les débuts / fins de plage passent par boundaryCheck, les actions de l'utilisateur par verifyLater(). */
    Connections {
        target: Veille
        function onResumed() { if (root.available) root.verifyLater(); else availProc.running = true; }
    }
    Timer {
        interval: root.available ? 300000 : 20000
        running: true
        repeat: true
        triggeredOnStart: true
        onTriggered: {
            // Se re-sonde si la toute premiere verification (au demarrage de
            // l'ile) etait tombee avant que hyprsunset.service soit vraiment
            // pret (course possible juste apres un redemarrage) : sans ca,
            // `available` restait a false pour de bon et pushLive() ne
            // faisait plus jamais rien jusqu'a un changement manuel du mode.
            if (!root.available) {
                availProc.running = true;
                return;
            }
            root.verifyLater();
        }
    }

    Process {
        id: restartProc
        command: ["systemctl", "--user", "restart", "hyprsunset"]
        onExited: { root.pushLive(); root.verifyLater(); }
    }

    Process {
        id: availProc
        command: ["sh", "-c", "which hyprsunset && pgrep -x hyprsunset >/dev/null"]
        onExited: function(exitCode) {
            root.available = (exitCode === 0);
            if (root.available && root.pendingMode !== "") {
                var m = root.pendingMode;
                root.pendingMode = "";
                root.applyMode(m);
            } else if (!root.available) {
                root.pendingMode = "";
                root.notify("Filtre de nuit indisponible", "hyprsunset n’est pas installé ou le service ne tourne pas.");
            } else {
                // Disponible, rien en attente : pousse quand meme l'etat
                // courant (demarrage normal de l'ile, ou re-sonde apres une
                // course au boot ou le demon n'etait pas encore pret).
                root.pushLive();
            }
        }
    }

    Component.onCompleted: availProc.running = true
}
