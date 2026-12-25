pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io

/**
 * Bascule du thème (dynamique, manuel ; il n'y a plus de thème clair), partagée par la page
 * Thème de l'île (ThemeSurface) et la fenêtre Réglages : écrire
 * Flags.paletteMode ne suffit pas, il faut régénérer la palette (wallcolors.py
 * ou generate-dynamique-island-colors.sh) puis recharger Hyprland et
 * kitty. En manuel, chaque changement de teinte / saturation reconstruit la
 * palette, avec un délai pour qu'un glissement ne lance pas un calcul par pixel.
 */
Singleton {
    id: root

    /** Thème courant. « Dynamique » = valeur "dark" (accent matugen sur fond
     *  noir) ; les anciens "static" et "dynamic" (surfaces teintées) y sont
     *  fusionnés. */
    readonly property string mode: (Flags.paletteMode === "static" || Flags.paletteMode === "dynamic" || Flags.paletteMode === "light") ? "dark" : Flags.paletteMode

    // Plus de thème clair : un ancien réglage « light » repasse en sombre.
    Component.onCompleted: if (Flags.paletteMode === "light") Flags.paletteMode = "dark"

    property string hueArg: String(Math.round(Flags.manualHue))
    property string modeArg: "dark"
    property string satArg: String(Flags.manualSat)

    readonly property string reloadTail: "hyprctl reload >/dev/null 2>&1; \"$HOME/.config/Scripts/pywal/generate-kitty-colors.sh\" >/dev/null 2>&1 || true; ( \"$HOME/.config/Scripts/pywal/generate-spicetify-colors.sh\" >/dev/null 2>&1 & )"

    /** Une génération de palette est en cours. */
    readonly property bool busy: darkProc.running || engineProc.running

    function applyManual() {
        hueArg = String(Math.round(Flags.manualHue));
        modeArg = "dark";
        satArg = String(Flags.manualSat);
        applyTimer.restart();
    }

    function applyMode(v) {
        if (v === "dynamic" || v === "light")
            v = "dark";
        Flags.paletteMode = v;
        if (v === "manual")
            applyManual();
        else if (v === "dark")
            darkProc.running = true;
    }

    /** Style de palette matugen : régénère l'île, GTK/Qt (et le terminal si matugen
     *  est le moteur du terminal) avec le nouveau type de schéma. */
    function applyScheme(v) {
        Flags.matugenScheme = v;
        if (Flags.paletteMode === "manual")
            applyManual();
        else if (root.mode === "dark")
            darkProc.running = true;
        engineProc.running = true;
    }

    /** Moteur « matugen » du terminal et des applis pywal (voir wal-matugen.sh) :
     *  on le rejoue seulement s'il est déjà actif. */
    Process {
        id: engineProc
        command: ["sh", "-c",
            "[ \"$(head -n 1 \"$HOME/.local/state/pywal/backend\" 2>/dev/null)\" = matugen ] && "
            + "\"$HOME/.config/Scripts/pywal/wal-backend-selector.sh\" matugen >/dev/null 2>&1; true"]
    }

    Connections {
        target: Flags
        function onManualHueChanged() {
            if (Flags.paletteMode === "manual")
                root.applyManual();
        }
        function onManualSatChanged() {
            if (Flags.paletteMode === "manual")
                root.applyManual();
        }
        // « Noir profond » et style (Material / verre liquide) choisissent les surfaces écrites par wallcolors.py
        // (noires, ou Material 3 comme Android) : on régénère la palette (22/12/2026).
        function onDeepBlackChanged() { root.regenSurfaces(); }
        function onUiStyleChanged() { root.regenSurfaces(); }
    }

    function regenSurfaces() {
        if (root.mode === "dark")
            surfTimer.restart();
    }
    Timer {
        id: surfTimer
        interval: 400
        repeat: false
        onTriggered: darkProc.running = true
    }

    Timer {
        id: applyTimer
        interval: 260
        repeat: false
        onTriggered: paletteProc.running = true
    }

    Process {
        id: paletteProc
        command: ["sh", "-c",
            "wallscript=\"" + Config.hyprPath("scripts", "wallcolors.py") + "\"; python3 \"$wallscript\" --hue \"$1\" \"$2\" \"$3\" && " + root.reloadTail,
            "sh", root.hueArg, root.modeArg, root.satArg]
    }

    /** « Dynamique » : accent matugen, fond noir profond (voir wallcolors.py --black). */
    Process {
        id: darkProc
        command: ["sh", "-c",
            "\"$HOME/.config/Scripts/pywal/generate-dynamique-island-colors.sh\" --dark >/dev/null 2>&1; " + root.reloadTail]
    }
}
