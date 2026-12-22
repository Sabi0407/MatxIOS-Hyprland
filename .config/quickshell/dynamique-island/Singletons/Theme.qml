pragma Singleton
import QtQuick
import Quickshell

/**
 * Pill palette. Two sources: the curated dark hex below is the identity
 * and the default, used whenever the theme is on Light or Dark. On Dynamic the
 * surfaces and the whole accent ramp follow the wallpaper through the matugen-fed
 * `Dyn` singleton (Manual feeds it a user-picked hue through wallcolors.py), while
 * the text family, veils and shadow stay locked here so copy keeps its
 * contrast on any generated background. Each token is a single ternary, so the
 * static modes render byte-identical to the fixed themes and only the colours
 * that should breathe with the wallpaper do.
 */
Singleton {
    /** Legacy "static" (the old warm-brown theme) maps onto the black pill. */
    readonly property string mode: (Flags.paletteMode === "static" || Flags.paletteMode === "dynamic" || Flags.paletteMode === "light") ? "dark" : Flags.paletteMode
    // "dark" (Sombre) generates from the real pywal palette forced to a deep
    // black surface (see ThemeSurface.qml's darkProc), same Dyn.* pipeline as
    // Dynamique/Manuel instead of the old hardcoded warm-orange static hex.
    readonly property bool dyn: mode === "dynamic" || mode === "manual" || mode === "dark"

    /**
     * Bright warm pop shared by the flame glow, charging glyphs, the recording
     * countdown, the unread inbox dot, the calendar's today cell and the held
     * power tile. The dynamic branch uses the wallpaper accent (Dyn.primary):
     * matugen's on-primary-container does not populate here and collapses the
     * token to black, while the accent always loads and contrasts the pill
     * surface. The static branches keep the fixed warm hex.
     */
    readonly property color onGlow: dyn ? Dyn.primary : "#ff9a64"

    readonly property color verm:     dyn ? Qt.darker(Dyn.primary, 1.18) : "#c0442b"
    readonly property color vermLit:  dyn ? Dyn.primary : "#e0563b"
    readonly property color vermDeep: dyn ? Dyn.primaryContainer : "#a3371f"
    readonly property color cream:    dyn ? Dyn.cream : ("#ececec")
    readonly property color bright:   dyn ? Dyn.bright : ("#ffffff")
    /** Verre liquide : les trois niveaux de texte discret (dim, faint, ghost) sont remontés vers le texte principal, car le fond clair flouté derrière le voile
     *  les rendait illisibles (mesuré le 12/12/2026 sur le fond le plus clair : initiales du calendrier à 1,8:1, jours du mois voisin à 1,8:1 ; cibles ≥ 3:1). */
    function lift(c, k) { return glassLiquid ? Qt.tint(c, Qt.alpha(cream, k)) : c; }
    readonly property color dim:      lift(dyn ? Dyn.dim : Qt.color("#8c8c8c"), 0.50)
    /** Surfaces teintées par l'accent matugen du fond d'écran (style Material, mode palette dynamique) : le noir de base prend une pointe de couleur. */
    readonly property bool tinted: dyn && Flags.tintSurfaces
    function tintOf(base, k) { return tinted ? Qt.tint(Qt.color(base), Qt.alpha(Dyn.primary, Math.min(0.6, k * Flags.tintAmount / 100))) : Qt.color(base); }
    /** Material + « Noir profond » : noir pur (#000000), sans teinte ni élévation (voir Ui.reliefK). */
    readonly property bool deep: Flags.uiStyle !== "classic" && Flags.deepBlack
    readonly property color cardTop:  deep ? "#000000" : (dyn ? tintOf(Dyn.surfaceContainerHigh, 0.16) : ("#171717"))
    readonly property color cardBot:  deep ? "#000000" : (dyn ? tintOf(Dyn.surfaceContainerLow, 0.12) : ("#0c0c0c"))
    readonly property color border:   dyn ? Dyn.outlineVariant : ("#2b2b2b")
    readonly property color shadow:     Qt.rgba(0, 0, 0, 0.55)
    readonly property color tileBg:   deep ? "#000000" : (dyn ? tintOf(Dyn.surface, 0.10) : ("#141414"))
    // Verre liquide : le fond (flou du fond d'écran) est plus clair que l'île opaque, le gris « discret » se confondait avec lui : on l'éclaircit de 45 % vers le texte principal.
    readonly property color subtle:   dyn ? (glassLiquid ? Qt.tint(Dyn.subtle, Qt.alpha(cream, 0.45)) : Dyn.subtle) : ("#a8a8a8")
    /** Verre liquide (Glass + effet liquide) : fond d'île translucide et flouté ; fonds de boutons et texte discret remontés d'un cran pour rester lisibles (même règle que Ui.liquid, sans dépendre de Ui). */
    readonly property bool glassLiquid: Flags.uiStyle === "classic"   // le verre est toujours liquide : l'ancien verre « par défaut » a été supprimé (14/11/2026)
    readonly property color faintBase: dyn ? (Dyn.faint) : ("#6a6a6a")
    readonly property color faint:    m3 ? Qt.tint(faintBase, Qt.alpha(subtle, 0.7)) : (glassLiquid ? lift(Qt.tint(faintBase, Qt.alpha(subtle, 0.80)), 0.45) : faintBase)
    readonly property color iconDim:  dyn ? Dyn.iconDim : ("#bdbdbd")
    /** Style Material (tout sauf « classic ») : pas de filets, la séparation passe par l'espace et la teinte. */
    readonly property bool m3: Flags.uiStyle !== "classic"
    readonly property color hair:     m3 ? "transparent" : Qt.alpha(cream, 0.13)
    readonly property color hairSoft: m3 ? "transparent" : Qt.alpha(cream, 0.08)
    readonly property color sheen:    Qt.alpha(cream, 0.07)
    /** Warm cream-paper tint used at low alpha for hover/selected rows and hairline separators, independent of dyn so it stays paper-warm. Reuse via Qt.alpha(Theme.wash, x) rather than re-deriving the RGB. */
    readonly property color wash:     Qt.rgba(0.94, 0.88, 0.84, 1.0)
    readonly property color vermDim:   dyn ? Qt.darker(Dyn.primary, 1.5) : "#8a5440"
    readonly property color vermDimDeep: dyn ? Qt.darker(Dyn.primary, 2.2) : "#5a3526"
    readonly property color vermBurn:  dyn ? Qt.darker(Dyn.primaryContainer, 1.1) : "#8a2c14"
    readonly property color tickRest:  dyn ? Dyn.tickRest : ("#c2c2c2")
    readonly property color threadBg:  Qt.alpha(cream, 0.13)
    readonly property color flameCore: dyn ? Qt.lighter(onGlow, 1.03) : "#ffd9c2"
    readonly property color flameGlow: dyn ? onGlow : "#ff9a64"

    /**
     * Flame canvas ramp: literal hex strings (color type won't work), fed
     * directly to Canvas addColorStop/strokeStyle. A color property serializes
     * to #aarrggbb and corrupts the gradient render, so the dynamic branch passes
     * matugen's raw hex strings through untouched rather than any Qt.darker math.
     */
    readonly property string flameInk:   dyn ? Dyn.primary : "#f0795a"
    readonly property string flameEmber: dyn ? Dyn.primaryContainer : "#7e2812"
    readonly property string flameBurn:  dyn ? Dyn.primaryContainer : "#8a2c14"
    readonly property string flameTip:   dyn ? Dyn.inkPrimaryContainer : "#ffb38a"
    /** États (débit Jellysync, etc.) : tons adoucis pour rester dans la DA
     *  chaude de l'île plutôt que des couleurs système saturées. Le rouge
     *  est celui déjà utilisé pour les échecs de dépôt. */
    readonly property color stateBad:  "#e0533f"
    readonly property color stateMid:  "#eea24a"
    readonly property color stateGood: "#63c27f"
    readonly property color stateFast: "#4fc3d9"
    readonly property color todayWarm: dyn ? onGlow : "#ffb38a"
    readonly property color ghost:     lift(dyn ? Dyn.surfaceContainerHighest : Qt.color("#242424"), 0.65)
    readonly property color frameBg:      Qt.alpha(cream, m3 ? 0.08 : (glassLiquid ? 0.10 : 0.055))
    readonly property color frameBorder:  Qt.alpha(cream, 0.10)
    readonly property color creamMenu:     Qt.alpha(cream, 0.82)
    readonly property real shadowOpacity: m3 ? 0.28 : 0.5
    /**
     * Snapshot of the system families, not a binding: Qt.fontFamilies() is not
     * notifiable, so a font dropped onto the pill re-registers through
     * refreshFonts() once its FontLoader is ready.
     */
    property var fontFamilies: Qt.fontFamilies()
    function refreshFonts() { fontFamilies = Qt.fontFamilies(); }
    // Police de l'île (22/12/2026). Material : Roboto Flex, la police d'Android ; verre liquide : Inter Display, l'équivalent
    // libre de SF Pro (Apple). Avant : JetBrains Mono partout.
    // Les icônes sont des tracés (GlyphIcon), pas des glyphes de police : rien ne dépend de la police choisie.
    readonly property string font: Flags.uiStyle === "classic" ? "Inter Display" : "Roboto Flex"
    /** Police des fenêtres (Réglages, Archiver, Git…) : la même que l'île et que GTK / Qt (ui-fonts.sh). */
    readonly property string fontUi: Flags.uiStyle === "classic" ? "Inter Display" : "Roboto Flex"

    /**
     * MPRIS trackArtists arrives as a JS array from some players and as a
     * plain string from others (Spotify); calling join on the string throws
     * and kills the whole binding. Handles both, falls back to trackArtist.
     */
    function joinArtists(artists, single) {
        if (artists && typeof artists.join === "function" && artists.length > 0)
            return artists.join(", ");
        if (artists && String(artists).length > 0)
            return String(artists);
        return single ? String(single) : "";
    }
}
