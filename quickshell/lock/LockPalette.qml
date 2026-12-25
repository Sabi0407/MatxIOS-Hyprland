import QtQuick
import Quickshell
import Quickshell.Io

// Couleurs de l'écran de verrouillage : fichier hyprlock-colors.conf (nom historique), généré depuis la palette de l'île par
// generate-hyprlock-colors.sh, lu une seule fois au démarrage.
Scope {
    id: root
    property color bg: "#0a0a0a"
    property color text: "#e3e2e3"
    property color subtle: "#a4a4a5"
    property color surface: "#1c1c1d"
    property color accent: "#b2c9df"
    readonly property color danger: "#ff4757"
    readonly property color warn: "#ffa502"

    function parse(txt) {
        var re = /^\$(\w+)\s*=\s*rgba\((\d+),\s*(\d+),\s*(\d+),\s*([\d.]+)\)/gm, m, v = {};
        while ((m = re.exec(txt)) !== null)
            v[m[1]] = Qt.rgba(m[2] / 255, m[3] / 255, m[4] / 255, parseFloat(m[5]));
        if (v.lock_bg !== undefined) bg = v.lock_bg;
        if (v.lock_text !== undefined) text = v.lock_text;
        if (v.lock_subtle !== undefined) subtle = v.lock_subtle;
        if (v.lock_surface !== undefined) surface = v.lock_surface;
        if (v.lock_accent !== undefined) accent = v.lock_accent;
    }

    FileView {
        path: Quickshell.env("HOME") + "/.config/hypr/colors/hyprlock-colors.conf"
        blockLoading: true
        Component.onCompleted: root.parse(text())
    }
}
