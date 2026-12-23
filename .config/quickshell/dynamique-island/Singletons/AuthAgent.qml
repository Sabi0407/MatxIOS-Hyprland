pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Hyprland
import Quickshell.Services.Polkit

/**
 * Agent polkit de l'île : les demandes de mot de passe (pkexec des mises à
 * jour, Flatpak, montages…) s'affichent dans une carte de l'île au lieu de
 * la fenêtre hyprpolkitagent. Un seul agent par session : hyprpolkitagent
 * n'est plus lancé par autostart.lua, mais si l'île n'arrive pas à
 * s'enregistrer (Quickshell trop ancien, autre agent déjà là), elle le
 * relance en secours pour qu'on ne reste jamais sans demande de mot de passe.
 */
Singleton {
    id: root

    readonly property var agent: agentLoader.item
    readonly property var flow: agent ? agent.flow : null
    readonly property bool active: agent !== null && agent.isActive && agent.flow !== null
    readonly property bool registered: agent !== null && agent.isRegistered
    /** Écran où afficher la carte : l'écran externe s'il est branché et allumé, sinon celui qui a le focus à la demande. */
    property string mon: ""
    /** Demande de l'utilisateur (22/12/2026) : pkexec toujours sur l'écran externe quand il est là. Repli sur l'écran qui a
     *  le focus (FocusMon, fiable même quand Hyprland.focusedMonitor reste nul) si l'externe est éteint ou absent de
     *  Quickshell.screens : la carte ne doit jamais partir sur un écran où aucune île n'existe. */
    function targetScreen() {
        // Écrans actifs de Quickshell (lecture immédiate, écrans éteints exclus) : avant, Displays.external (chargé en
        // arrière-plan au premier usage) était encore vide à la première demande et la carte retombait sur l'autre écran.
        var ext = "";
        for (var i = 0; i < Quickshell.screens.length; i++) {
            var n = Quickshell.screens[i].name || "";
            if (n.indexOf("eDP") !== 0 && n.indexOf("HEADLESS") !== 0) { ext = n; break; }
        }
        var choix = ext.length ? ext : (FocusMon.name || "");
        console.info("[auth] carte pkexec sur", choix || "(écran actif)", "— externe :", ext || "aucun");
        return choix;
    }
    // Filet : si le signal de début de demande manquait, la demande est préparée dès qu'elle devient active.
    onActiveChanged: if (active && !_begun) begin()

    // ── Détail de la demande (22/12/2026) : commande lancée en root, qui la demande, destructrice ou non (auth-info.py).
    property string cmd: ""
    property string prog: ""
    property string by: ""
    property bool danger: false
    /** Méthode utilisée, pour l'historique : mot de passe validé, ou YubiKey demandée (AuthCard met keySeen). */
    property bool viaPassword: false
    property bool keySeen: false
    property bool _begun: false
    /** Issue de la demande, d'après les signaux explicites (isSuccessful n'est pas encore à jour quand isCompleted passe à vrai). */
    property bool _ok: false
    property bool _cancelled: false
    property bool _logged: false
    /** Annulation automatique : sans réponse pendant ce délai (relancé à chaque action dans la carte), ou à l'écran verrouillé. */
    readonly property int timeoutMs: 60000
    property real deadline: 0
    property string endReason: ""
    property string lastTitle: ""
    function begin() {
        root._begun = true;
        root.mon = root.targetScreen();
        root.cmd = ""; root.prog = ""; root.by = ""; root.danger = false;
        root.viaPassword = false; root.keySeen = false; root.endReason = "";
        root._ok = false; root._cancelled = false; root._logged = false;
        root.deadline = Date.now() + root.timeoutMs;
        expire.restart();
        info.running = false;
        info.running = true;
        // Carte sur un autre écran que celui qu'on regarde : repère + petit son sur l'écran actif, pour ne pas la rater.
        var f = FocusMon.name || "";
        if (root.mon.length && f.length && f !== root.mon) {
            OsdMsg.text = "Demande d'autorisation sur " + (root.mon.indexOf("eDP") === 0 ? "l'écran du portable" : "l'écran externe");
            OsdMsg.icon = "lock";
            OsdMsg.target = f;
            OsdMsg.pulse();
            Sounds.play("dialog-information");
        }
    }
    /** Action dans la carte (frappe, clic) : le délai repart de zéro. */
    function touch() { if (root.active) { root.deadline = Date.now() + root.timeoutMs; expire.restart(); } }
    Timer {
        id: expire
        interval: root.timeoutMs
        onTriggered: if (root.active) { root.endReason = "sans réponse depuis 60 s"; root.cancel(); }
    }
    Connections {
        target: Notifs
        function onLockedChanged() { if (Notifs.locked && root.active) { root.endReason = "écran verrouillé"; root.cancel(); } }
        function onMutedLoadedChanged() { root.ensureQuiet(); }
    }
    Process {
        id: info
        command: ["python3", Quickshell.env("HOME") + "/.config/quickshell/dynamique-island/scripts/auth-info.py"]
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    var o = JSON.parse(this.text);
                    root.cmd = o.cmd || ""; root.prog = o.prog || ""; root.by = o.by || ""; root.danger = !!o.danger;
                } catch (e) {}
            }
        }
    }
    onTitleChanged: if (title.length) lastTitle = title

    // ── Historique des autorisations root : centre de notifications, sans pop-up (règle « mute » de l'appli).
    readonly property string histApp: "Autorisations root"
    function ensureQuiet() { if (Notifs.mutedLoaded && Notifs.appRule(root.histApp) === "") Notifs.setAppRule(root.histApp, "mute"); }
    Component.onCompleted: ensureQuiet()
    function logEnd(ok, cancelled) {
        var etat = ok ? "Accordée" : (cancelled ? "Annulée" : "Refusée");
        var corps = [];
        if (root.cmd.length) corps.push(root.cmd);
        var methode = ok ? (root.viaPassword ? "mot de passe" : (root.keySeen ? "YubiKey" : "")) : "";
        if (methode.length) corps.push(methode);
        if (root.by.length) corps.push("demandé par " + root.by);
        if (root.endReason.length) corps.push(root.endReason);
        Quickshell.execDetached(["notify-send", "-a", root.histApp, "-i", ok ? "security-high" : "security-low",
            etat + " · " + (root.lastTitle || "Authentification"), corps.join(" · ")]);
        root._begun = false;
        expire.stop();
    }
    Connections {
        target: root.flow
        ignoreUnknownSignals: true
        function onAuthenticationSucceeded() { root._ok = true; }
        function onAuthenticationRequestCancelled() { root._cancelled = true; }
        function onIsCompletedChanged() {
            if (!root.flow || !root.flow.isCompleted) return;
            var f = root.flow;
            // Après les autres signaux de fin (réussite / annulation), une seule entrée par demande.
            Qt.callLater(function () {
                if (root._logged) return;
                root._logged = true;
                root.logEnd(root._ok || (f && f.isSuccessful), root._cancelled || (f && f.isCancelled));
            });
        }
    }

    /** Titre lisible : la mise à jour en cours, sinon le message polkit. */
    /** Libellé fourni par l'appelant pour la prochaine demande (ex.
     *  « Afficher le mot de passe Wi-Fi ») ; remis à "" par l'appelant. */
    property string pendingLabel: ""
    readonly property string title: {
        if (!root.flow) return "";
        if (root.pendingLabel.length) return root.pendingLabel;
        if (Updates.running) return "Mise à jour du système";
        if (Camera.toggling) return Camera.enabled ? "Couper la caméra" : "Rétablir la caméra";
        if (Vpn.homeToggling) return Vpn.homeConnected ? "Couper le Home VPN" : "Activer le Home VPN";
        // Titres lisibles des demandes fréquentes (commande lue par auth-info.py, sinon l'action polkit).
        var a = flow.actionId || "", p = root.prog;
        if (a === "fr.your-user.jelly-mount" || p === "jelly-mount")
            return root.cmd.indexOf("umount") >= 0 ? "Démonter les partages Jellyfin" : "Monter les partages Jellyfin";
        if (p === "pacman") return "Paquets (pacman)";
        if (/^(mkfs|mke2fs|mkswap|mkntfs|mkexfatfs)/.test(p)) return "Formater une clé ou un disque";
        if (p === "e2label" || p === "fatlabel" || p === "exfatlabel") return "Renommer une clé";
        if (p === "cours-lock") return "Activer le mode cours";
        if (p === "cours-unlock") return "Quitter le mode cours";
        if (p === "cryptsetup") return "Chiffrement de disque";
        if (p === "systemctl") return "Gérer un service";
        if (p === "true") return "Test d'autorisation";
        if (a.indexOf("Flatpak") >= 0) return "Flatpak";
        if (a.indexOf("udisks") >= 0) return a.indexOf("unlock") >= 0 ? "Ouvrir un disque chiffré" : (a.indexOf("mount") >= 0 ? "Monter un disque" : "Disques");
        if (a.indexOf("NetworkManager") >= 0) return "Réseau";
        if (a.indexOf("login1") >= 0) return "Alimentation";
        if (a.indexOf("systemd1") >= 0) return "Gérer un service";
        if (p.length) return "Exécuter en root : " + p;
        return "Authentification requise";
    }

    /** /etc/pam.d/polkit-1 demande le mot de passe AVANT la YubiKey
     *  (pam_unix avant pam_u2f) : Entrée vide = passer à la YubiKey. Lu
     *  dans le fichier (lisible par tous) pour ne proposer le bouton
     *  « YubiKey » que si la config le gère — sinon un envoi vide compterait
     *  comme un échec (pam_faillock). */
    readonly property bool passwordFirst: {
        var t = pamFile.text();
        var u = t.search(/^\s*auth\s+.*pam_unix\.so/m), k = t.search(/^\s*auth\s+.*pam_u2f\.so/m);
        return u >= 0 && k >= 0 && u < k;
    }
    FileView {
        id: pamFile
        path: "/etc/pam.d/polkit-1"
        watchChanges: true
        printErrors: false
        onFileChanged: reload()
    }

    function submit(pw) { if (root.flow) { if (pw && pw.length) root.viaPassword = true; root.flow.submit(pw); } }
    function cancel() { if (root.flow) root.flow.cancelAuthenticationRequest(); }

    /* Un seul agent polkit par session : un hyprpolkitagent resté d'un
     * secours précédent (lancé pendant un redémarrage de l'île) gardait la
     * place, et toutes les demandes (MAJ pacman/yay/Flatpak) passaient par
     * sa fenêtre au lieu de la carte de l'île. Au démarrage on le ferme
     * donc AVANT de créer l'agent de l'île (Loader activé ensuite). */
    Process {
        id: freeSlot
        running: true
        command: ["sh", "-c", "pkill -x hyprpolkitagent; sleep 0.5; true"]
        onExited: agentLoader.active = true
    }
    Loader {
        id: agentLoader
        active: false
        sourceComponent: PolkitAgent {
            onAuthenticationRequestStarted: root.begin()
        }
    }

    // Secours : l'île n'arrive vraiment pas à s'enregistrer (30 s après le
    // démarrage, pas pendant un simple redémarrage) → hyprpolkitagent.
    Timer {
        interval: 30000
        repeat: true
        running: agentLoader.active && !root.registered
        onTriggered: Quickshell.execDetached(["sh", "-c",
            "pgrep -x hyprpolkitagent >/dev/null || exec /usr/lib/hyprpolkitagent/hyprpolkitagent"])
    }
}
