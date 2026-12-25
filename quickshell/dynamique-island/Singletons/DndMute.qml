pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io

/**
 * Ne pas déranger coupe aussi le son : la sortie audio par défaut est mise en sourdine quand le mode est allumé par l'utilisateur,
 * et rendue à l'extinction (jamais « dé-muet » si elle était déjà muette). L'état d'avant est gardé dans
 * ~/.local/state/dynamique-island/dnd-audio-prev pour survivre à un redémarrage de l'île.
 * Ne coupent PAS le son : les emprunts de DndHold (enregistrement, partage d'écran, mode cours qui coupe déjà le sien),
 * le mode Film / présentation (on veut entendre le film), la plage programmée (stamp posé par Notifs) et le démarrage.
 */
Singleton {
    id: root

    readonly property bool ready: true
    /** Posé par les changements automatiques de Flags.dnd (plage programmée) : un changement dans les 1,5 s n'est pas une action de l'utilisateur. */
    property double autoStamp: 0
    readonly property string prevFile: Quickshell.env("HOME") + "/.local/state/dynamique-island/dnd-audio-prev"

    Process { id: proc }
    function run(script) {
        proc.command = ["sh", "-c", script, "sh", root.prevFile];
        proc.running = true;
    }
    function mute() {
        root.run("f=\"$1\"; mkdir -p \"$(dirname \"$f\")\"; "
            + "[ -e \"$f\" ] || { if wpctl get-volume @DEFAULT_AUDIO_SINK@ | grep -q MUTED; then echo muted; else echo unmuted; fi; } > \"$f\"; "
            + "wpctl set-mute @DEFAULT_AUDIO_SINK@ 1");
    }
    function restore() {
        root.run("f=\"$1\"; [ -f \"$f\" ] || exit 0; [ \"$(cat \"$f\")\" = unmuted ] && wpctl set-mute @DEFAULT_AUDIO_SINK@ 0; rm -f \"$f\"");
    }

    Timer {
        id: settle
        interval: 80
        onTriggered: {
            if (!Flags.dnd) { root.restore(); return; }
            if (!Flags.dndMute || !Notifs.dndSettled || DndHold.active || Presentation.on
                    || Date.now() - root.autoStamp < 1500)
                return;
            root.mute();
        }
    }
    /** Au démarrage (ou rechargement) : si le mode a été éteint pendant que l'île ne tournait pas, le son coupé par lui est rendu. */
    Timer {
        running: true
        interval: 5000
        onTriggered: if (!Flags.dnd) root.restore()
    }
    Connections {
        target: Flags
        function onDndChanged() { settle.restart(); }
    }
}
