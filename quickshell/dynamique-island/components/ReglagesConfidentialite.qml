pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Io
import "../Singletons"

/**
 * Page « Confidentialité » de la fenêtre Réglages.
 *  - Caméra : état (Camera.qml), coupée à chaque ouverture de session
 *    (ligne modprobe -r de autostart.lua, via hypr-autostart.py).
 *  - YubiKey : verrouillage au retrait (yubikey-lock-watch.service) et
 *    nettoyage (clés SSH effacées, trousseau refermé, clés USB chiffrées reverrouillées : yubikey-watch.service).
 *  - Notifications : contenu masqué (automatique pendant un partage d'écran).
 */
Column {
    id: page

    property string tab: ""

    width: parent ? parent.width : 0
    spacing: Ui.pageGap

    readonly property string home: Quickshell.env("HOME")
    readonly property string state: Quickshell.env("XDG_STATE_HOME") || (page.home + "/.local/state")
    readonly property string autostart: page.home + "/.config/Scripts/quickshell/hypr-autostart.py"
    readonly property string camMotif: "modprobe -r uvcvideo"

    property bool camAtBoot: false      // caméra coupée à chaque session
    readonly property string blockFile: "/etc/modprobe.d/uvcvideo-off.conf"
    property bool camBlocked: false     // pilote bloqué dès le démarrage (niveau système)
    property bool ykLock: false
    property bool ykClean: false

    function refresh() { if (!probe.running) probe.running = true; }
    Component.onCompleted: refresh()

    Process {
        id: probe
        command: ["sh", "-c",
            "python3 \"$1\" get \"$2\"; "
            + "systemctl --user is-active yubikey-lock-watch.service; systemctl --user is-active yubikey-watch.service",
            "sh", page.autostart, page.camMotif, page.state]
        stdout: StdioCollector {
            onStreamFinished: {
                var l = this.text.trim().split("\n");
                page.camAtBoot = l[0] === "on";
                page.ykLock = l[1] === "active";
                page.ykClean = l[2] === "active";
            }
        }
    }
    Process {
        id: blockProbe
        command: ["test", "-f", page.blockFile]
        running: true
        onExited: (code) => page.camBlocked = code === 0
    }
    /** Pose / retire le blocage système : pkexec (la fenêtre de mot de passe est celle de l'île). */
    Process {
        id: blockSet
        onExited: blockProbe.running = true
    }
    function setBlocked(on) {
        if (blockSet.running) return;
        blockSet.command = on
            ? ["pkexec", "sh", "-c", "echo 'blacklist uvcvideo' > " + page.blockFile]
            : ["pkexec", "rm", "-f", page.blockFile];
        blockSet.running = true;
    }
    Process {
        id: runner
        onExited: page.refresh()
    }
    function run(cmd) {
        if (runner.running) return;
        runner.command = cmd;
        runner.running = true;
    }
    function service(name, on) {
        page.run(["systemctl", "--user", on ? "enable" : "disable", "--now", name]);
    }

    // ── CAMÉRA ─────────────────────────────────────────────────────────
    ReglagesGroupe {
        title: "Caméra"
        note: "Coupée = pilote déchargé : aucune appli ne peut l'utiliser. Super+F10 la rallume."

        SettingsRow {
            name: !Camera.present ? "Caméra absente" : Camera.enabled ? (Camera.inUse ? "Allumée · utilisée en ce moment" : "Allumée") : "Coupée"
            icon: Camera.enabled ? "webcam" : "webcam-off"
            LinkToggle {
                on: Camera.enabled
                onToggled: Camera.toggle()
            }
        }
        SettingsRow {
            info: "La caméra est coupée à chaque ouverture de session ; F10 ou Super+F10 la rallume."
            name: "Couper à chaque démarrage"
            icon: "lock"
            LinkToggle {
                on: page.camAtBoot
                onToggled: page.run(["python3", page.autostart, "set", page.camMotif, page.camAtBoot ? "off" : "on"])
            }
        }
        SettingsRow {
            name: "Bloquer le pilote dès le démarrage"
            info: "Écrit /etc/modprobe.d/uvcvideo-off.conf (pkexec) : aucune appli ne voit la caméra tant que c'est actif."
            icon: "lock-round"
            last: true
            LinkToggle {
                on: page.camBlocked
                onToggled: page.setBlocked(!page.camBlocked)
            }
        }
    }

    // ── PRESSE-PAPIER ──────────────────────────────────────────────────
    ReglagesGroupe {
        title: "Mots de passe copiés"
        note: "Une copie faite depuis Proton Pass, Vaultwarden, Bitwarden ou KeePassXC (ou annoncée comme sensible par l'application) n'entre jamais dans l'historique du presse-papier, et le presse-papier est vidé après ce délai, sauf si vous avez copié autre chose entre-temps. Un gestionnaire dans une extension de navigateur n'est reconnu que si le titre de l'onglet le montre (coffre Vaultwarden)."
        SettingsRow {
            info: "Un mot de passe copié est effacé du presse-papiers après ce délai."
            flag: "clipSecretSec"
            name: "Vider le presse-papier après"
            status: Flags.clipSecretSec > 0 ? Flags.clipSecretSec + " secondes" : "désactivé"
            icon: "clipboard"
            last: true
            ReglagesSelect {
                options: [{ label: "Non", value: 0 }, { label: "15 s", value: 15 }, { label: "30 s", value: 30 }, { label: "60 s", value: 60 }]
                value: Flags.clipSecretSec
                onPicked: (v) => Flags.clipSecretSec = v
            }
        }
    }

    // ── YUBIKEY ────────────────────────────────────────────────────────
    ReglagesGroupe {
        adv: true
        title: "Retrait de la YubiKey"
        folded: true

        SettingsRow {
            info: "Retirer la YubiKey verrouille aussitôt la session."
            name: "Verrouiller l'écran"
            icon: "lock"
            LinkToggle {
                on: page.ykLock
                onToggled: page.service("yubikey-lock-watch.service", !page.ykLock)
            }
        }
        SettingsRow {
            info: "Retirer la YubiKey referme aussi le trousseau, oublie les clés SSH chargées et démonte les clés USB chiffrées."
            name: "Fermer trousseau, clés SSH et USB"
            icon: "lock-round"
            last: true
            LinkToggle {
                on: page.ykClean
                onToggled: page.service("yubikey-watch.service", !page.ykClean)
            }
        }
    }
}
