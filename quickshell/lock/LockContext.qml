import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Services.Pam
import "Singletons"

// Authentification de l'écran de verrouillage, en DEUX contextes PAM indépendants :
//  - « key » (pam/u2f)  : démarre tout de suite, attend le toucher de la YubiKey, aucun mot de passe.
//  - « pw »  (pam/pw)   : démarre à Entrée avec ce qui est tapé (pam_unix + faillock).
// Ils tournent en parallèle : taper le mot de passe n'attend jamais la clé (le défaut de hyprlock).
Scope {
    id: root
    signal unlocked()

    property string buffer: ""        // saisie courante (partagée entre les écrans)
    property bool busy: false         // mot de passe en cours de vérification
    property bool failed: false       // dernier mot de passe refusé
    property int fails: 0             // refus depuis le verrouillage
    property bool caps: false         // Verr. Maj
    // idle | checking | touch (la clé attend un toucher) | absent (pas de clé) | retry (toucher raté)
    property string keyState: "idle"
    property bool _sawMsg: false
    property bool done: false
    property bool unlocking: false    // succès : l'écran s'efface avant le vrai déverrouillage
    readonly property real startMs: Date.now()
    property bool _counted: false     // un refus n'est compté qu'une fois (completed et error peuvent se suivre)
    // Veille de la clé : sans activité pendant 15 min, on cesse d'attendre le toucher (la LED de la YubiKey arrête de
    // clignoter) ; Entrée (ou un rebranchement) la réveille. QS_LOCK_SLEEP_SECS pour tester.
    property bool sleeping: false
    readonly property int sleepSecs: {
        var e = parseInt(Quickshell.env("QS_LOCK_SLEEP_SECS"));
        return e > 0 ? e : 900;
    }

    readonly property string pamDir: {
        var e = Quickshell.env("QS_LOCK_PAMDIR");
        return (e && e.length) ? e : decodeURIComponent(Qt.resolvedUrl("pam").toString().replace("file://", ""));
    }

    /** Une activité (touche, souris) repousse la mise en veille de la clé. */
    function poke() {
        if (!sleeping && !done) sleepTimer.restart();
        // Première touche / mouvement : rend le rétroéclairage éteint par le verrou (au plus une fois toutes les 2 s).
        var now = Date.now();
        if (now - _wakeMs > 2000) {
            _wakeMs = now;
            Quickshell.execDetached([Quickshell.env("HOME") + "/.config/Scripts/system/verrouillage/lock-wake.sh"]);
        }
    }
    property real _wakeMs: 0

    function sleepKey() {
        if (done || sleeping) return;
        if (keyState !== "touch" && keyState !== "retry" && keyState !== "checking") return;   // pas de clé qui attend : rien à éteindre
        sleeping = true;
        keyRetry.stop();
        if (key.active) key.abort();
        keyState = "sleep";
    }

    function wake() {
        if (!sleeping) return;
        sleeping = false;
        keyState = "idle";
        sleepTimer.restart();
        startKey();
    }

    Timer { id: sleepTimer; interval: root.sleepSecs * 1000; running: true; repeat: true; onTriggered: root.sleepKey() }
    onBufferChanged: poke()

    function submit() {
        if (done) return;
        wake();   // Entrée réveille la clé, même sans mot de passe tapé
        if (busy || buffer.length === 0) return;
        busy = true;
        failed = false;
        _counted = false;
        if (!pw.start()) { busy = false; noteFail(); }
    }

    function noteFail() {
        if (_counted) return;
        _counted = true;
        fails++;
        failed = true;
        buffer = "";
    }

    function startKey() {
        if (done || key.active || sleeping) return;
        _sawMsg = false;
        keyState = "checking";
        if (!key.start()) { keyState = "absent"; keyRetry.restart(); }
    }

    // Branchement / débranchement de la clé : on relance l'attente (sinon un contexte bloqué
    // sur l'ancien périphérique ne verrait jamais la clé rebranchée).
    function restartKey() {
        if (done) return;
        if (sleeping) { wake(); return; }   // rebranchement : la clé se réveille
        if (key.active) key.abort();
        keyRetry.restart();
    }

    function checkCaps() { if (!capsProc.running) capsProc.running = true; }

    function finish() {
        if (done) return;
        done = true;
        if (key.active) key.abort();
        unlocking = true;
        unlockDelay.start();
    }
    Timer { id: unlockDelay; interval: LockMotion.ms(800); onTriggered: root.unlocked() }

    PamContext {
        id: pw
        configDirectory: root.pamDir
        config: "qslock-pw"
        onPamMessage: {
            if (pw.responseRequired) pw.respond(root.buffer);
        }
        onCompleted: result => {
            root.busy = false;
            if (result === PamResult.Success) {
                root.buffer = "";
                root.finish();
            } else {
                root.noteFail();
            }
        }
        onError: error => {
            root.busy = false;
            root.noteFail();
            console.warn("[lock] erreur PAM (mot de passe) :", PamError.toString(error));
        }
    }

    PamContext {
        id: key
        configDirectory: root.pamDir
        config: "qslock-u2f"
        onPamMessage: {
            root._sawMsg = true;
            root.keyState = "touch";
        }
        onCompleted: result => {
            if (root.sleeping) return;
            if (result === PamResult.Success) { root.finish(); return; }
            root.keyState = root._sawMsg ? "retry" : "absent";
            keyRetry.restart();
        }
        onError: error => {
            if (root.sleeping) return;
            root.keyState = "absent";
            console.warn("[lock] erreur PAM (clé) :", PamError.toString(error));
            keyRetry.restart();
        }
    }

    // Reprise après échec (clé absente : on réessaie doucement, ça ne coûte presque rien).
    Timer {
        id: keyRetry
        interval: 1200
        onTriggered: root.startKey()
    }

    // Événements USB sur les périphériques HID (la YubiKey en est un) : relance l'attente.
    Process {
        command: ["udevadm", "monitor", "--udev", "--subsystem-match=hidraw"]
        running: true
        stdout: SplitParser {
            onRead: line => { if (/^UDEV\s+\[/.test(line)) hidDebounce.restart(); }
        }
    }
    Timer { id: hidDebounce; interval: 500; onTriggered: root.restartKey() }

    Process {
        id: capsProc
        command: ["sh", "-c", "cat /sys/class/leds/*capslock/brightness 2>/dev/null | grep -qx 1"]
        onExited: code => root.caps = (code === 0)
    }

    Component.onCompleted: { startKey(); checkCaps(); }
}
