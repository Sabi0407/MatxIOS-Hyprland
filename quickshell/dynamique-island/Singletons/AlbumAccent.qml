pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Hyprland
import Quickshell.Io

/**
 * Accent tiré de la pochette : tant qu'un morceau avec un nom d'album joue, l'île et la bordure de la fenêtre active prennent
 * la couleur vive de la pochette ; à l'arrêt, les couleurs du fond d'écran reviennent. Réglages › Fond d'écran › Effets du bureau.
 * Pour Spotify, seulement quand sa fenêtre est à l'écran : dès qu'on la quitte, le fond reprend la main, musique ou pas.
 * `color` vide = pas de pochette à suivre (Dyn garde alors l'accent du fond d'écran).
 */
Singleton {
    id: root

    property string color: ""
    property string found: ""            // couleur de la pochette du morceau en cours
    property bool spotifyShown: false
    readonly property bool fromSpotify: !!Players.active && String(Players.active.dbusName || "").toLowerCase().indexOf("spotify") >= 0
    readonly property string target: (!fromSpotify || spotifyShown) ? found : ""
    onTargetChanged: apply()

    readonly property string wanted: (Flags.albumAccent && Players.album.length > 0 && Players.active && Players.active.isPlaying)
        ? String(Players.artUrl || "") : ""
    readonly property string home: Quickshell.env("HOME")

    // Une courte attente : entre deux morceaux le lecteur repasse un instant par « arrêté » et « sans pochette ».
    onWantedChanged: settle.restart()
    Timer {
        id: settle
        interval: root.wanted === "" ? 3000 : 400
        onTriggered: {
            if (root.wanted === "") {
                root.found = "";
                return;
            }
            probe.running = false;
            probe.command = ["python3", root.home + "/.config/quickshell/dynamique-island/scripts/album-color.py", root.wanted];
            probe.running = true;
        }
    }
    Process {
        id: probe
        stdout: StdioCollector {
            onStreamFinished: {
                var c = this.text.trim();
                root.found = /^#[0-9a-f]{6}$/.test(c) ? c : "";
            }
        }
    }

    function apply() {
        if (root.target === root.color)
            return;
        root.color = root.target;
        if (root.color === "")
            Quickshell.execDetached([root.home + "/.config/Scripts/pywal/generate-hyprland-colors.sh"]);
        else
            root.paint();
    }

    // Spotify est-il à l'écran ? Relu à chaque changement de bureau ou de fenêtre.
    Timer {
        id: look
        interval: 150
        running: true
        onTriggered: { see.running = false; see.running = true; }
    }
    Process {
        id: see
        command: ["sh", root.home + "/.config/quickshell/dynamique-island/scripts/spotify-visible.sh"]
        stdout: StdioCollector {
            onStreamFinished: root.spotifyShown = this.text.trim() === "true"
        }
    }

    function paint() {
        if (root.color === "")
            return;
        // Même intensité que les couleurs du fond (generate-hyprland-colors.sh) : discrète en verre liquide.
        var soft = Flags.uiStyle === "classic";
        var on = "rgba(" + root.color.slice(1) + (soft ? "80)" : "ff)"), glow = "rgba(" + root.color.slice(1) + (soft ? "22)" : "55)");
        Quickshell.execDetached(["hyprctl", "eval", "hl.config({ general = { col = { active_border = { colors = {'" + on + "', '" + on
            + "'}, angle = 45 } } }, decoration = { glow = { color = { colors = {'" + glow + "', '" + glow + "'}, angle = 45 } } } })"]);
    }
    // Un rechargement de Hyprland ou un changement de fond remet les couleurs du fond : on repose celles de la pochette.
    Connections {
        target: Hyprland
        function onRawEvent(event) {
            if (event.name === "configreloaded" && root.color !== "")
                repaint.restart();
            else if (/^(activespecial|workspace|focusedmon|openwindow|closewindow|movewindow|monitor)/.test(event.name))
                look.restart();
        }
    }
    FileView {
        path: (Quickshell.env("XDG_STATE_HOME") || (root.home + "/.local/state")) + "/dynamique-island-wallpaper"
        watchChanges: true
        printErrors: false
        onFileChanged: if (root.color !== "") repaint.restart()
    }
    Timer { id: repaint; interval: 6000; onTriggered: root.paint() }
}
