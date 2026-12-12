pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io

/**
 * Live wallpaper-derived palette. matugen writes a small colour JSON on every
 * wallpaper change (via wallcolors.py) and this singleton watches it, so the
 * tokens update the moment the wallpaper does. Theme reads these only while the
 * dynamic-palette flag is on; otherwise the curated washi hex wins. Defaults are
 * a warm fallback so a missing file still yields a usable scheme. Surfaces and
 * the accent ramp come from here; text stays locked in Theme for contrast.
 */
Singleton {
    id: root

    /** Matugen coupé pour l'île : les couleurs sont figées sur celles du moment (instantané dans Flags.frozenPalette),
     *  le fond d'écran ne les change plus et rien ne retombe sur la palette orange d'origine. */
    readonly property var frozen: {
        if (Flags.islandMatugen || Flags.frozenPalette === "") return null;
        try { return JSON.parse(Flags.frozenPalette); } catch (e) { return null; }
    }
    function pick(k, live) { return root.frozen && root.frozen[k] ? root.frozen[k] : live; }
    /** Instantané des couleurs actuelles (à appeler juste avant de couper matugen). */
    function freeze() {
        var o = {};
        var keys = ["surface","surface_container","surface_container_low","surface_container_high","surface_container_highest","primary","primary_container","on_primary_container","outline","outline_variant","cream","bright","subtle","dim","faint","icon_dim","tick_rest"];
        for (var i = 0; i < keys.length; i++) o[keys[i]] = adapter[keys[i]];
        Flags.frozenPalette = JSON.stringify(o);
    }
    // Matugen coupé sans instantané (réglage antérieur) : on fige les couleurs actuelles dès que les fichiers sont lus.
    Timer {
        running: !Flags.islandMatugen && Flags.frozenPalette === ""
        interval: 1500
        onTriggered: root.freeze()
    }

    readonly property string surface: root.pick("surface", adapter.surface)
    readonly property string surfaceContainerLow: root.pick("surface_container_low", adapter.surface_container_low)
    readonly property string surfaceContainerHigh: root.pick("surface_container_high", adapter.surface_container_high)
    readonly property string surfaceContainerHighest: root.pick("surface_container_highest", adapter.surface_container_highest)
    readonly property string primary: root.pick("primary", adapter.primary)
    readonly property string primaryContainer: root.pick("primary_container", adapter.primary_container)
    readonly property string onPrimaryContainer: root.pick("on_primary_container", adapter.on_primary_container)
    readonly property string outline: root.pick("outline", adapter.outline)
    readonly property string outlineVariant: root.pick("outline_variant", adapter.outline_variant)
    readonly property string cream: root.pick("cream", adapter.cream)
    readonly property string bright: root.pick("bright", adapter.bright)
    readonly property string subtle: root.pick("subtle", adapter.subtle)
    readonly property string dim: root.pick("dim", adapter.dim)
    readonly property string faint: root.pick("faint", adapter.faint)
    readonly property string iconDim: root.pick("icon_dim", adapter.icon_dim)
    readonly property string tickRest: root.pick("tick_rest", adapter.tick_rest)

    FileView {
        id: file
        path: (Quickshell.env("XDG_CACHE_HOME") || (Quickshell.env("HOME") + "/.cache")) + "/dynamique-island/colors.json"
        blockLoading: true
        watchChanges: true
        printErrors: false

        onFileChanged: reload()

        JsonAdapter {
            id: adapter
            property string surface: "#0a0a0a"
            property string surface_container: "#151515"
            property string surface_container_low: "#101010"
            property string surface_container_high: "#1c1c1d"
            property string surface_container_highest: "#262626"
            property string primary: "#a9c7ff"
            property string primary_container: "#266cc3"
            property string on_primary_container: "#ffffff"
            property string outline: "#4a4b4b"
            property string outline_variant: "#2f2f2f"
            property string cream: "#e1e2ea"
            property string bright: "#e6e6ed"
            property string subtle: "#a3a4ab"
            property string dim: "#797a82"
            property string faint: "#5a5b62"
            property string icon_dim: "#c2c6d4"
            property string tick_rest: "#d2d4df"
        }
    }
}
