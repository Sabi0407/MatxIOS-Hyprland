pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Hyprland

/**
 * Branchement / débranchement d'écrans (remplace le démon gestion-hotplug-ecrans.sh, qui écoutait le socket lui-même) :
 * l'île écoute les événements Hyprland et lance ~/.config/Scripts/hypr/gestion-hotplug-ecrans.sh pour chacun. La logique
 * (choix de disposition HDMI, capot, audio, curseur, bureau à restaurer) reste dans le script :
 *   event "<événement>>>données"  traite un événement (les suivants attendent, un à la fois) ;
 *   track                         retient le bureau actif (changement de bureau / d'écran) pour le restaurer au débranchement ;
 *   init                          état initial (HDMI déjà branché), une fois par session.
 */
Singleton {
    id: root

    readonly property bool ready: true
    readonly property string script: Quickshell.env("HOME") + "/.config/Scripts/hypr/gestion-hotplug-ecrans.sh"
    readonly property var hotplug: ["monitoradded", "monitoraddedv2", "monitorremoved", "monitorremovedv2", "configreloaded"]

    Timer { id: trackTimer; interval: 400; onTriggered: Quickshell.execDetached(["bash", root.script, "track"]) }

    // Une fois par session (marqueur dans XDG_RUNTIME_DIR) : un redémarrage de l'île ne rejoue pas le choix HDMI.
    Timer {
        interval: 4000
        running: true
        onTriggered: Quickshell.execDetached(["sh", "-c",
            'f="${XDG_RUNTIME_DIR:-/tmp}/dynamique-island-hotplug-init"; [ -e "$f" ] || { : > "$f"; exec bash "$1" init; }', "_", root.script])
    }

    // Contrôle de la configuration Hyprland : après chaque rechargement (et une fois au démarrage), une erreur de syntaxe prévient
    // tout de suite par une notification au lieu de rester invisible (la config précédente continue de tourner).
    property string lastCfgErr: ""
    Process {
        id: cfgCheck
        command: ["hyprctl", "configerrors"]
        stdout: StdioCollector {
            onStreamFinished: {
                var t = this.text.trim();
                if (t.length === 0 || /^no errors/i.test(t)) { root.lastCfgErr = ""; return; }
                if (t === root.lastCfgErr) return;
                root.lastCfgErr = t;
                Quickshell.execDetached(["notify-send", "-u", "critical", "-a", "Hyprland", "-i", "dialog-error-symbolic",
                    "Erreur dans la configuration Hyprland", t.split("\n").slice(0, 3).join("\n")]);
            }
        }
    }
    Timer { id: cfgTimer; interval: 900; onTriggered: if (!cfgCheck.running) cfgCheck.running = true }
    Timer { interval: 9000; running: true; onTriggered: { cfgTimer.restart(); guardAlert.running = true; } }

    // Alerte de la garde des réglages (config-guard.sh, lancée avant l'île) : si un fichier d'état était corrompu et a été
    // restauré, le script l'écrit dans guard-alert.txt. L'île n'était pas encore là pour recevoir sa notification : elle la
    // lit ici (9 s après le démarrage), l'affiche en critique et efface le fichier.
    Process {
        id: guardAlert
        command: ["sh", "-c", "f=\"${XDG_STATE_HOME:-$HOME/.local/state}/dynamique-island/guard-alert.txt\"; [ -s \"$f\" ] && { cat \"$f\"; rm -f \"$f\"; }; true"]
        stdout: StdioCollector {
            onStreamFinished: {
                var t = this.text.trim();
                if (t.length === 0) return;
                Quickshell.execDetached(["notify-send", "-u", "critical", "-a", "Île", "-i", "dialog-warning-symbolic",
                    "Réglages restaurés depuis une sauvegarde", t]);
            }
        }
    }

    // Fond d'écran : à chaque branchement / débranchement, l'écran qui n'a pas encore de fond reçoit l'image courante (sinon il restait noir) ;
    // un écran qui a déjà son propre fond le garde (wallpaper.sh sync).
    Timer { id: wallTimer; interval: 2200; onTriggered: wallSync.running = true }
    // Disposition, fréquence et VRR retenus pour cet écran, une fois le mode appliqué par le script du capot (quelques secondes après le branchement).
    Timer { id: storedTimer; interval: 7000; onTriggered: { Displays.refresh(); storedApply.restart(); } }
    Timer { id: storedApply; interval: 1300; onTriggered: Displays.applyStored() }
    Process {
        id: wallSync
        command: ["sh", "-c", "w=\"$HOME/.config/quickshell/dynamique-island/scripts/wallpaper.sh\"; exec bash \"$w\" sync"]
    }

    Connections {
        target: Hyprland
        function onRawEvent(event) {
            var n = event.name;
            if (n === "monitoradded" || n === "monitoraddedv2" || n === "monitorremoved" || n === "monitorremovedv2") wallTimer.restart();
            if (n === "monitoraddedv2") storedTimer.restart();
            if (n === "configreloaded") cfgTimer.restart();
            if (root.hotplug.indexOf(n) >= 0)
                Quickshell.execDetached(["bash", root.script, "event", n + ">>" + String(event.data || "")]);
            else if (n === "workspacev2" || n === "focusedmon" || n === "focusedmonv2")
                trackTimer.restart();
        }
    }
}
