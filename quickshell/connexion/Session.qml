import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Services.Greetd
import "Singletons"

// Connexion par greetd (même interface que LockContext du verrou pour Ecran.qml : buffer, busy, failed, fails, caps, keyState,
// unlocking, submit…). greetd ne mène qu'UNE conversation PAM (le verrou en mène deux en parallèle) :
//  - Entrée : la session greetd est créée à ce moment-là et ton mot de passe répond à la première question de PAM ;
//  - Entrée sur un champ vide : la réponse vide fait passer PAM au module suivant, la YubiKey (« Touche ta YubiKey ») ;
//  - Échap pendant l'attente de la clé : la session greetd est annulée, on peut retaper un mot de passe.
// Les messages d'information de PAM (pam_u2f « cue ») sont acquittés par Quickshell lui-même ; seules les questions attendent une
// réponse. Après un refus, Quickshell annule la session greetd : la saisie suivante en recrée une.
// CONNEXION_ESSAI=1 (outils/essai.sh) : Échap sur un champ vide quitte, Veille / Redémarrer / Éteindre ne sont que simulés.
// CONNEXION_LANCER (vrai greetd sur tty3, systeme/essai.toml) : vraie connexion, mais boutons simulés aussi.
Scope {
    id: root
    required property var donnees

    property string buffer: ""
    property bool busy: false
    property bool failed: false
    property int fails: 0
    property string raisonEchec: ""            // « mdp » : mot de passe refusé ; « cle » : refus pendant l'attente de la YubiKey
    property bool caps: false
    property string keyState: "idle"           // idle | touch (PAM attend le toucher de la clé)
    property bool keyPresent: false            // une YubiKey est branchée (vendeur USB 1050)
    property string info: ""                   // message à afficher sous la pilule (clé, confirmation…)
    property string erreur: ""                 // problème de greetd (pas un mauvais mot de passe)
    property bool done: false
    property bool unlocking: false             // succès : l'écran s'efface, puis la session démarre
    readonly property bool essai: Quickshell.env("CONNEXION_ESSAI") === "1"
    readonly property bool boutonsSimules: essai || commandeEssai.length > 0
    property var reponse: null                 // réponse à donner à la prochaine question de PAM
    property bool question: false              // PAM attend une réponse et on n'en avait pas

    // ── Sessions (.desktop de /usr/share/wayland-sessions) ; Hyprland par défaut ──
    property var sessions: []
    property int sessionIndex: 0
    readonly property var session: sessions.length ? sessions[Math.min(sessionIndex, sessions.length - 1)]
        : ({ fichier: "hyprland.desktop", nom: "Hyprland", exec: "start-hyprland", bureau: "Hyprland" })
    function sessionSuivante() { if (sessions.length > 1) sessionIndex = (sessionIndex + 1) % sessions.length; }

    function poke() { if (confirmation !== "") { confirmation = ""; info = ""; } }
    function checkCaps() { if (!capsProc.running) capsProc.running = true; }

    function submit() {
        if (done || busy) return;
        poke();
        failed = false;
        erreur = "";
        info = "";
        if (!Greetd.available) { erreur = "greetd est introuvable : connexion impossible"; return; }
        if (donnees.utilisateur.length === 0) { erreur = "Utilisateur inconnu (theme.json manquant)"; return; }
        // Entrée sur un champ vide sans clé branchée : rien à tenter (un essai raté compterait pour le verrouillage du compte)
        if (buffer.length === 0 && !keyPresent && !essai) { info = "Tape ton mot de passe (aucune YubiKey branchée)"; return; }
        busy = true;
        if (question) {
            question = false;
            Greetd.respond(buffer);
        } else {
            reponse = buffer;
            if (Greetd.state === GreetdState.Inactive) Greetd.createSession(donnees.utilisateur);
        }
    }

    /** Échap pendant une vérification ou l'attente de la clé : on abandonne cette tentative. */
    function annuler() {
        if (done) return;
        if (Greetd.state !== GreetdState.Inactive) Greetd.cancelSession();
        reponse = null;
        question = false;
        busy = false;
        keyState = "idle";
        info = "";
    }

    function noteFail() {
        fails++;
        failed = true;
        buffer = "";
    }

    /** Texte d'un message de PAM, en français pour les plus courants. */
    function traduire(m) {
        if (/touch|fido|u2f|yubikey|toucher|touche/i.test(m)) return "Touche ta YubiKey";
        return m.replace(/\s*[:.]\s*$/, "");
    }

    Connections {
        target: Greetd
        function onAuthMessage(message, error, responseRequired, echoResponse) {
            if (responseRequired) {
                if (root.reponse !== null) {
                    var r = root.reponse;
                    root.reponse = null;
                    Greetd.respond(r);
                } else {
                    // nouvelle question de PAM (rare : mot de passe expiré…) : la prochaine saisie y répondra
                    root.question = true;
                    root.busy = false;
                    root.info = root.traduire(message);
                }
                return;
            }
            if (error) { root.erreur = root.traduire(message); return; }
            if (/touch|fido|u2f|yubikey|toucher|touche/i.test(message)) root.keyState = "touch";
            root.info = root.traduire(message);
        }
        function onAuthFailure(message) {
            root.raisonEchec = root.keyState === "touch" ? "cle" : "mdp";
            root.busy = false;
            root.keyState = "idle";
            root.info = "";
            root.reponse = null;
            root.question = false;
            root.noteFail();
        }
        function onReadyToLaunch() {
            root.keyState = "idle";
            root.info = "";
            root.finish();
        }
        function onError(error) {
            root.busy = false;
            root.keyState = "idle";
            root.reponse = null;
            root.question = false;
            root.erreur = "greetd : " + error;
        }
    }

    function finish() {
        if (done) return;
        done = true;
        unlocking = true;
        buffer = "";
        launchDelay.start();
    }
    // le temps de l'animation de sortie (l'horloge s'envole dans la pilule), puis la session démarre et l'écran se ferme
    Timer { id: launchDelay; interval: Mouvement.ms(800); onTriggered: root.lancer() }
    // CONNEXION_LANCER (essai sur tty3, systeme/essai.toml) : une commande inoffensive remplace la session, qui prouve seulement
    // que la connexion a réussi ; aucun second bureau ne démarre.
    readonly property string commandeEssai: Quickshell.env("CONNEXION_LANCER") || ""
    function citer(s) { return "'" + String(s).replace(/'/g, "'\\''") + "'"; }
    // greetd colle les éléments de cmd avec des espaces dans « /bin/sh -c ". /etc/profile; . ~/.profile; exec <cmd>" » : on lui
    // passe donc une seule ligne de shell. La session passe par le shell de connexion de l'utilisateur (zsh -l), comme avec ly :
    // ~/.zshenv et ~/.zprofile sont lus (SSH_AUTH_SOCK…). Sa sortie va dans ~/.local/state/greetd-session.log (comme
    // ~/ly-session.log avant) : greetd la brancherait sinon sur le tty (logo et lignes DEBUG de Hyprland visibles).
    function lancer() {
        var commande = commandeEssai.length ? commandeEssai
            : String(root.session.exec).replace(/%[fFuUdDnNickvm]/g, "").trim()
              + " >\"$HOME/.local/state/greetd-session.log\" 2>&1";
        var bureau = root.session.bureau || root.session.nom;
        Greetd.launch(["\"${SHELL:-/bin/sh}\" -l -c " + citer("exec " + commande)],
            ["XDG_SESSION_TYPE=wayland", "XDG_SESSION_DESKTOP=" + bureau, "XDG_CURRENT_DESKTOP=" + bureau], true);
    }

    // ── Veille / Redémarrer / Éteindre : un second clic dans les 3 s confirme (un clic par erreur n'éteint rien) ──
    property string confirmation: ""
    readonly property var verbes: ({ veille: "mettre en veille", redemarrer: "redémarrer", eteindre: "éteindre" })
    function agir(action) {
        if (done) return;
        if (confirmation !== action) {
            confirmation = action;
            info = "Clique encore pour " + verbes[action];
            confirmTimer.restart();
            return;
        }
        confirmation = "";
        info = "";
        if (boutonsSimules) { info = "Essai : « " + verbes[action] + " » simulé"; return; }
        Quickshell.execDetached(["systemctl", action === "eteindre" ? "poweroff" : (action === "redemarrer" ? "reboot" : "suspend")]);
    }
    Timer { id: confirmTimer; interval: 3000; onTriggered: { if (root.confirmation !== "") { root.confirmation = ""; root.info = ""; } } }

    Process {
        id: sessionsProc
        running: true
        command: ["sh", "-c", "for f in /usr/share/wayland-sessions/*.desktop; do [ -f \"$f\" ] || continue; "
            + "printf '%s\\t%s\\t%s\\t%s\\n' \"${f##*/}\" \"$(sed -n 's/^Name=//p' \"$f\" | head -n1)\" "
            + "\"$(sed -n 's/^Exec=//p' \"$f\" | head -n1)\" \"$(sed -n 's/^DesktopNames=//p' \"$f\" | head -n1 | cut -d';' -f1)\"; done"]
        stdout: StdioCollector {
            onStreamFinished: {
                var l = [], def = 0;
                var lines = this.text.split("\n");
                for (var i = 0; i < lines.length; i++) {
                    var f = lines[i].split("\t");
                    if (f.length < 3 || f[2].length === 0) continue;
                    if (f[0] === "hyprland.desktop") def = l.length;
                    l.push({ fichier: f[0], nom: f[1] || f[0], exec: f[2], bureau: f[3] || "" });
                }
                root.sessions = l;
                root.sessionIndex = def;
            }
        }
    }

    // ── YubiKey branchée ? (vendeur USB Yubico 1050) : relu à chaque événement USB ──
    Process {
        id: keyProc
        command: ["sh", "-c", "grep -qsx 1050 /sys/bus/usb/devices/*/idVendor"]
        onExited: code => root.keyPresent = (code === 0)
    }
    Process {
        running: true
        command: ["udevadm", "monitor", "--udev", "--subsystem-match=usb"]
        stdout: SplitParser { onRead: line => { if (/^UDEV\s+\[/.test(line)) keyDebounce.restart(); } }
    }
    Timer { id: keyDebounce; interval: 600; onTriggered: if (!keyProc.running) keyProc.running = true }

    Process {
        id: capsProc
        command: ["sh", "-c", "cat /sys/class/leds/*capslock/brightness 2>/dev/null | grep -qx 1"]
        onExited: code => root.caps = (code === 0)
    }

    Component.onCompleted: { keyProc.running = true; checkCaps(); }
}
