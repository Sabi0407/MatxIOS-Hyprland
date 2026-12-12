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
    /** Écran où afficher la carte (celui qui a le focus à la demande). */
    property string mon: ""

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
        if ((flow.actionId || "").indexOf("Flatpak") >= 0) return "Flatpak";
        if ((flow.actionId || "").indexOf("udisks") >= 0) return "Disques";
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

    function submit(pw) { if (root.flow) root.flow.submit(pw); }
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
            onAuthenticationRequestStarted: {
                var m = Hyprland.focusedMonitor;
                root.mon = m ? m.name : "";
            }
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
