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
        var keys = ["surface","surface_container","surface_container_low","surface_container_high","surface_container_highest","primary","primary_container","on_primary_container","outline","outline_variant","cream","bright","subtle","dim","faint","icon_dim","tick_rest",
                    "on_primary","secondary","secondary_container","on_secondary_container","tertiary","tertiary_container","on_tertiary_container","error","error_container","on_error_container"];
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
    // Pendant un morceau, la couleur de la pochette remplace l'accent du fond d'écran (AlbumAccent).
    readonly property string primary: AlbumAccent.color !== "" ? AlbumAccent.color : root.pick("primary", adapter.primary)
    readonly property string primaryContainer: AlbumAccent.color !== "" ? String(Qt.darker(AlbumAccent.color, 1.9)) : root.pick("primary_container", adapter.primary_container)
    readonly property string inkPrimaryContainer: root.pick("on_primary_container", adapter.on_primary_container)
    readonly property string outline: root.pick("outline", adapter.outline)
    readonly property string outlineVariant: root.pick("outline_variant", adapter.outline_variant)
    readonly property string cream: root.pick("cream", adapter.cream)
    readonly property string bright: root.pick("bright", adapter.bright)
    readonly property string subtle: root.pick("subtle", adapter.subtle)
    readonly property string dim: root.pick("dim", adapter.dim)
    readonly property string faint: root.pick("faint", adapter.faint)
    readonly property string iconDim: root.pick("icon_dim", adapter.icon_dim)
    readonly property string tickRest: root.pick("tick_rest", adapter.tick_rest)
    // Rôles Material 3 complets (22/12/2026), écrits par wallcolors.py sous leur nom matugen : les mêmes qu'Android.
    // « ink » et non « on » : une propriété « onX » liée à une expression reste VIDE quand l'objet a aussi une propriété « x »
    // (QML la prend pour un gestionnaire d'événement). C'était le cas de l'ancien onPrimaryContainer.
    readonly property string inkPrimary: root.pick("on_primary", adapter.on_primary)
    readonly property string secondary: root.pick("secondary", adapter.secondary)
    readonly property string secondaryContainer: root.pick("secondary_container", adapter.secondary_container)
    readonly property string inkSecondaryContainer: root.pick("on_secondary_container", adapter.on_secondary_container)
    readonly property string tertiary: root.pick("tertiary", adapter.tertiary)
    readonly property string tertiaryContainer: root.pick("tertiary_container", adapter.tertiary_container)
    readonly property string inkTertiaryContainer: root.pick("on_tertiary_container", adapter.on_tertiary_container)
    readonly property string error: root.pick("error", adapter.error)
    readonly property string errorContainer: root.pick("error_container", adapter.error_container)
    readonly property string inkErrorContainer: root.pick("on_error_container", adapter.on_error_container)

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
            // Repli : palette sombre de référence de Material 3 (fichier sans ces rôles).
            property string on_primary: "#381e72"
            property string secondary: "#ccc2dc"
            property string secondary_container: "#4a4458"
            property string on_secondary_container: "#e8def8"
            property string tertiary: "#efb8c8"
            property string tertiary_container: "#633b48"
            property string on_tertiary_container: "#ffd8e4"
            property string error: "#f2b8b5"
            property string error_container: "#8c1d18"
            property string on_error_container: "#f9dedc"
        }
    }
}
