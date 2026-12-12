pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io

/**
 * Qui consomme la bande passante : island-nethogs.py publie toutes les 2 s le
 * débit total, l'état "saturé" et les 3 plus gros consommateurs. La bulle
 * n'apparaît que si le lien sature ET que ce n'est pas seulement Jellysync
 * (déjà visible avec sa propre bulle).
 */
Singleton {
    id: root

    property real bps: 0
    property bool sat: false
    /** [[nom, octets/s], …] */
    property var top: []

    readonly property bool onlyJellysync: top.length > 0 && top[0][0] === "Samba"
        && top[0][1] >= 0.8 * bps && Jellysync.active
    /** Le navigateur qui télécharge occupe la ligne : la bulle de
     *  téléchargement l'affiche déjà, pas de doublon. */
    readonly property bool onlyDownloads: top.length > 0 && Downloads.busy
        && ["Firefox", "Brave", "Chromium"].indexOf(top[0][0]) >= 0 && top[0][1] >= 0.6 * bps
    /** Consommateurs affichés : au moins 0,1 Mo/s. */
    readonly property var shown: top.filter(function (t) { return t[1] >= 104857; })
    readonly property bool show: sat && shown.length > 0 && !onlyJellysync && !onlyDownloads

    function fmt(v) {
        var m = v / 1048576;
        if (m >= 1)
            return (m >= 10 ? Math.round(m) : m.toFixed(1)).toString().replace(".", ",") + " Mo/s";
        return Math.round(v / 1024) + " Ko/s";
    }

    Process {
        id: proc
        running: true
        command: [Quickshell.env("HOME") + "/.config/Scripts/system/ile/island-nethogs.py"]
        stdout: SplitParser {
            onRead: function (line) {
                try {
                    var d = JSON.parse(line);
                    root.bps = d.bps || 0;
                    root.sat = !!d.sat;
                    root.top = d.top || [];
                } catch (e) {}
            }
        }
        // Relancé s'il s'arrête (mise à jour de Python, erreur passagère).
        onExited: restart.start()
    }
    Timer {
        id: restart
        interval: 10000
        onTriggered: proc.running = true
    }
}
