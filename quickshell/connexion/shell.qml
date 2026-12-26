import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Wayland

// Écran de connexion Quickshell (greetd) : une carte Material au centre (heure, date, mot de passe), volontairement différente
// du verrou (grosse horloge, mot de passe dans la pilule de l'île en haut) ; voir Ecran.qml.
// En vrai : lancé par le petit Hyprland de l'écran de connexion (hyprland.lua de ce dossier), sous l'utilisateur « greeter ».
// Essai dans ta session, sans rien installer ni te connecter pour de vrai : outils/essai.sh (faux greetd, mot de passe « test »).
// Données (fond, photo, couleurs, polices) : dossier CONNEXION_DONNEES, rempli par outils/synchro.sh.
ShellRoot {
    id: shell
    // Identifiants différents des noms de propriétés : dans `Ecran { session: session }`, le « session » de droite désignerait la
    // propriété de l'écran elle-même (toujours vide), pas cet objet.
    Donnees { id: lesDonnees }
    // Repère dans le journal (journalctl -t connexion) : mesure du temps d'affichage de l'écran depuis l'ouverture de sa session
    Component.onCompleted: console.warn("connexion : écran prêt")
    Session { id: laSession; donnees: lesDonnees }

    // Écran qui reçoit le clavier : l'écran externe s'il y en a un, sinon le premier (CONNEXION_ECRAN=<sortie> l'impose : aperçus).
    readonly property string principal: {
        var s = Quickshell.screens, voulu = Quickshell.env("CONNEXION_ECRAN") || "";
        for (var j = 0; j < s.length; j++) if (s[j].name === voulu) return voulu;
        for (var i = 0; i < s.length; i++) if (s[i].name.indexOf("eDP") !== 0) return s[i].name;
        return s.length ? s[0].name : "";
    }

    // ── Personne ne se connecte : écran éteint après 1 min, mise en veille après 10 min sur batterie ──
    // Seulement pour le vrai écran (utilisateur « greeter ») : jamais dans les essais ni dans les aperçus de ta session.
    // Délais réglables pour les essais : CONNEXION_ECRAN_S, CONNEXION_VEILLE_S (secondes).
    readonly property bool veilleActive: Quickshell.env("USER") === "greeter" && !laSession.boutonsSimules
    function dpms(action) { Quickshell.execDetached(["hyprctl", "eval", "hl.dispatch(hl.dsp.dpms({ action = \"" + action + "\" }))"]); }
    IdleMonitor {
        enabled: shell.veilleActive
        timeout: parseInt(Quickshell.env("CONNEXION_ECRAN_S") || "60")
        onIsIdleChanged: shell.dpms(isIdle ? "off" : "on")
    }
    IdleMonitor {
        enabled: shell.veilleActive
        timeout: parseInt(Quickshell.env("CONNEXION_VEILLE_S") || "600")
        // Sur secteur (une entrée AC* à 1) : rien. Sur batterie : veille (la session active de l'écran y a droit sans mot de passe).
        onIsIdleChanged: if (isIdle && !veilleProc.running) veilleProc.running = true
    }
    Process {
        id: veilleProc
        command: ["sh", "-c", "for f in /sys/class/power_supply/AC*/online; do [ \"$(cat \"$f\" 2>/dev/null)\" = 1 ] && exit 0; done; systemctl suspend"]
    }

    // Pilotage pour les essais automatiques seulement (CONNEXION_IPC=1) : qs ipc -p <dossier> call connexion taper|entree|echap.
    IpcHandler {
        target: "connexion"
        enabled: Quickshell.env("CONNEXION_IPC") === "1"
        function taper(texte: string): void { laSession.buffer += texte; laSession.failed = false; }
        function entree(): void { laSession.submit(); }
        function echap(): void {
            if (laSession.busy) laSession.annuler();
            else laSession.buffer = "";
        }
        function etat(): string {
            return JSON.stringify({ buffer: laSession.buffer.length, busy: laSession.busy, failed: laSession.failed, fails: laSession.fails,
                keyState: laSession.keyState, info: laSession.info, erreur: laSession.erreur, unlocking: laSession.unlocking });
        }
    }

    Variants {
        model: Quickshell.screens
        PanelWindow {
            id: win
            required property var modelData
            screen: modelData
            readonly property bool principal: modelData.name === shell.principal
            WlrLayershell.layer: WlrLayer.Overlay
            WlrLayershell.namespace: "connexion"
            WlrLayershell.exclusionMode: ExclusionMode.Ignore
            WlrLayershell.keyboardFocus: principal ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None
            anchors { top: true; bottom: true; left: true; right: true }
            color: "black"
            Loader {
                anchors.fill: parent
                active: lesDonnees.loaded
                sourceComponent: Ecran {
                    session: laSession
                    donnees: lesDonnees
                    screenName: win.modelData.name
                    principal: win.principal
                }
            }
        }
    }
}
