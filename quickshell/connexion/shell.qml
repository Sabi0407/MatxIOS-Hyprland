import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Wayland

// Écran de connexion Quickshell (greetd), même allure que la face « Minimal » du verrou.
// En vrai : lancé par le petit Hyprland de l'écran de connexion (hyprland.lua de ce dossier), sous l'utilisateur « greeter ».
// Essai dans ta session, sans rien installer ni te connecter pour de vrai : outils/essai.sh (faux greetd, mot de passe « test »).
// Données (fond, photo, couleurs, polices) : dossier CONNEXION_DONNEES, rempli par outils/synchro.sh.
ShellRoot {
    id: shell
    // Identifiants différents des noms de propriétés : dans `Ecran { session: session }`, le « session » de droite désignerait la
    // propriété de l'écran elle-même (toujours vide), pas cet objet.
    Donnees { id: lesDonnees }
    Session { id: laSession; donnees: lesDonnees }

    // Écran qui reçoit le clavier : l'écran externe s'il y en a un, sinon le premier (CONNEXION_ECRAN=<sortie> l'impose : aperçus).
    readonly property string principal: {
        var s = Quickshell.screens, voulu = Quickshell.env("CONNEXION_ECRAN") || "";
        for (var j = 0; j < s.length; j++) if (s[j].name === voulu) return voulu;
        for (var i = 0; i < s.length; i++) if (s[i].name.indexOf("eDP") !== 0) return s[i].name;
        return s.length ? s[0].name : "";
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
