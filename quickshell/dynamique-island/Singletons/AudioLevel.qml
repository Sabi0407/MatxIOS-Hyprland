pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io

/**
 * Niveaux du son en cours pour les égaliseurs de l'île (4 bandes, 0 à 1).
 * La capture (scripts/audio-levels.py : pw-record sur le moniteur de la
 * sortie par défaut + FFT) ne tourne que tant qu'un égaliseur visible la
 * demande : chaque appelant déclare `AudioLevel.want("clé", true/false)`.
 */
Singleton {
    id: root

    property var levels: [0, 0, 0, 0]
    property var wanted: ({})
    readonly property bool running: capture.running

    function want(key, on) {
        var w = root.wanted;
        if (on) w[key] = true; else delete w[key];
        root.wanted = w;
        root.refresh();
    }
    function refresh() { root.anyWanted = Object.keys(root.wanted).length > 0; }
    property bool anyWanted: false
    onAnyWantedChanged: if (!anyWanted) root.levels = [0, 0, 0, 0]

    Process {
        id: capture
        running: root.anyWanted
        command: ["python3", Quickshell.shellPath("scripts/audio-levels.py")]
        stdout: SplitParser {
            onRead: function (l) {
                var p = l.split(" ");
                if (p.length === 4) root.levels = [parseFloat(p[0]), parseFloat(p[1]), parseFloat(p[2]), parseFloat(p[3])];
            }
        }
    }
}
