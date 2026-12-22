pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io

/**
 * Repères communs de la fenêtre Réglages : rythme (espacements, rayons),
 * couleur par catégorie (pastilles d'icônes), page affichée et état
 * plié/déplié des groupes (mémorisé entre deux ouvertures).
 */
Singleton {
    id: ui

    /** Style d'interface (Réglages › Apparence › Style) : surfaces Material unies, ou « classique » (verre, dégradés, liserés). */
    readonly property bool material: Flags.uiStyle !== "classic"
    /** Décor plat (sans reflets, dégradés ni liserés de verre) : Material, ou style par défaut avec le verre liquide coupé. La transparence, elle, ne dépend que de `material`. */
    readonly property bool flat: material
    /** Formes d'île ondulées (Material + réglage « Formes ondulées »). */
    readonly property bool wavy: false   // formes de l'île et des bulles : toujours lisses (l'ondulation des formes a été retirée le 14/11/2026)
    readonly property string styleScript: Quickshell.env("HOME") + "/.config/Scripts/system/ile/ui-style.sh"
    function setStyle(s) {
        if (Flags.uiStyle === s) return;
        Flags.uiStyle = s;
        Quickshell.execDetached([ui.styleScript, s]);
    }

    /** Clarté du verre : un seul choix pour l'opacité (île, kitty, Thunar) et la luminosité du flou. Valeurs du flou : glass-preset.sh. */
    function setClarity(c) {
        Flags.glassClarity = c;
        Flags.pillOpacity = c === "lisible" ? 0.70 : (c === "vitre" ? 0.32 : 0.45);
        Quickshell.execDetached([Quickshell.env("HOME") + "/.config/Scripts/system/ile/glass-preset.sh", "liquid", "quiet", c]);
    }

    /** Rétablit les réglages d'origine du verre liquide (opacité de l'île 45 %, applis 78 %, flou 14/3 lumineux, kitty et Thunar translucides ; la lisibilité du texte passe avant la transparence). */
    function resetGlass() {
        Flags.glassEffect = true;
        Flags.glassClarity = "equilibre";
        Quickshell.execDetached(["sh", "-c", Quickshell.env("HOME") + "/.config/Scripts/system/ile/glass-preset.sh liquid quiet equilibre; notify-send -a Style -i preferences-desktop-theme-symbolic 'Verre liquide rétabli'"]);
    }

    /** Fond des fenêtres et cartes : en Material, le même fond que l'île (pastille de l'heure) ; cartes = voile tonal par-dessus. */
    readonly property color surface: material ? Theme.cardTop : Theme.cardBot
    /** Verre liquide (Glass + « Verre liquide » activé) : fond de fenêtre translucide teinté, cartes en voile clair, liseré lumineux. */
    readonly property bool liquid: Theme.glassLiquid
    /** Liseré des bulles et cartes de l'île : noir en Glass classique, nul en Material, et clair en verre liquide (un verre a un bord lumineux, pas un cadre noir). */
    readonly property color edge: flat ? "transparent" : (liquid ? Qt.rgba(1, 1, 1, 0.10) : "black")
    /** Reflet du bord haut des cartes (GlassHighlight) et balayage au survol (Capsule). */
    readonly property color sheen: Qt.rgba(1, 1, 1, 0.16)
    /** Couleur du bord spéculaire du verre liquide (GlassRim) : blanc à peine teinté par l'accent matugen, pour que la vitre prenne un peu de la couleur du thème. */
    readonly property color rimColor: Qt.tint(Qt.rgba(1, 1, 1, 1), Qt.alpha(Theme.vermLit, 0.14))

    // ── Material Design 3 ──────────────────────────────────────────────
    /** Échelle typographique de l'île (px avant échelle `s`), calée sur les rôles M3 mais compacte : étiquette S/M/L, corps S/M, titre. Les nouveaux composants (M3Button, carte débit) l'utilisent ; le reste de l'île garde ses tailles libres. */
    readonly property var fs: ({ labelS: 10, labelM: 11.5, labelL: 12.5, bodyS: 11, bodyM: 12.5, title: 14 })
    /** Échelle de formes M3 : 4, 8, 12, 16, 28 et rond (≥ 100). En Glass, la valeur passe telle quelle. */
    function shape(px) {
        if (px >= 100 || px <= 0) return px;
        // Verre liquide : coins plus grands et concentriques façon iOS 26 (22/12/2026) : 10 petits boutons, 14 lignes,
        // 20 tuiles et cartes, 26 grands panneaux (avant : 8 / 12 / 16 au maximum).
        if (!material) return px <= 6 ? px : px <= 10 ? 10 : px <= 14 ? 14 : px <= 21 ? 20 : px <= 28 ? 26 : px;
        return px <= 6 ? 4 : px <= 10 ? 8 : px <= 14 ? 12 : px <= 21 ? 16 : 28;
    }
    /** Hauteur commune des puces (boutons d'action des toasts, filtres du journal, onglets du centre de notifications) : px avant échelle `s`. */
    readonly property int chipH: 24
    /** Jetons de forme M3 (px avant échelle `s`) : à utiliser avec `shape()` ci-dessus pour suivre le style. */
    readonly property int rXS: 4
    readonly property int rS: 8
    readonly property int rM: 12
    readonly property int rL: 16
    readonly property int rXL: 28
    /** Échelle typographique M3 complète [taille px, graisse, interlettrage px]. */
    readonly property var typeScale: ({
        labelS: [10, Font.DemiBold, 0.5], labelM: [11.5, Font.DemiBold, 0.4], labelL: [12.5, Font.DemiBold, 0.1],
        bodyS: [11, Font.Normal, 0.4], bodyM: [12.5, Font.Normal, 0.25], bodyL: [14, Font.Normal, 0.5],
        titleS: [12.5, Font.DemiBold, 0.1], titleM: [14, Font.DemiBold, 0.15], titleL: [17, Font.Medium, 0],
        headlineS: [21, Font.Medium, 0], headlineL: [26, Font.DemiBold, 0], displayS: [32, Font.Medium, 0]
    })
    /** Rôles M3 (22/12/2026) : palette dynamique = les vrais rôles matugen (secondaire, tertiaire, erreur et leurs
     *  conteneurs, comme Android). Hors palette dynamique, ou pendant un morceau (l'accent suit alors la pochette) :
     *  dérivés de l'accent (secondaire désaturé, tertiaire décalé de 60° de teinte, conteneurs teintés sur le fond des cartes). */
    readonly property bool m3Roles: Theme.dyn && AlbumAccent.color === ""
    readonly property real accHue: Theme.vermLit.hslHue >= 0 ? Theme.vermLit.hslHue : 0.6
    readonly property color secondary: m3Roles ? Dyn.secondary : Qt.hsla(accHue, Math.max(0.10, Theme.vermLit.hslSaturation * 0.35), Theme.vermLit.hslLightness, 1)
    readonly property color tertiary: m3Roles ? Dyn.tertiary : Qt.hsla((accHue + 0.17) % 1, Math.min(0.65, Math.max(0.3, Theme.vermLit.hslSaturation * 0.8)), Theme.vermLit.hslLightness, 1)
    readonly property color secondaryContainer: m3Roles ? Dyn.secondaryContainer : Qt.tint(Theme.cardTop, Qt.alpha(secondary, 0.30))
    readonly property color tertiaryContainer: m3Roles ? Dyn.tertiaryContainer : Qt.tint(Theme.cardTop, Qt.alpha(tertiary, 0.30))
    readonly property color errorContainer: m3Roles ? Dyn.errorContainer : Qt.tint(Theme.cardTop, Qt.alpha(Theme.stateBad, 0.30))
    /** Texte et icônes posés sur ces conteneurs (rôles « on_* » de M3 ; nommés « ink* », voir Dyn.qml). */
    readonly property color inkSecondaryContainer: m3Roles ? Dyn.inkSecondaryContainer : Theme.cream
    readonly property color inkTertiaryContainer: m3Roles ? Dyn.inkTertiaryContainer : Theme.cream
    readonly property color inkErrorContainer: m3Roles ? Dyn.inkErrorContainer : Theme.cream
    readonly property color error: m3Roles ? Dyn.error : Theme.stateBad
    /** Contour des boutons « outlined » M3 et des champs : le contour matugen. */
    readonly property color outlineColor: Qt.alpha(Theme.cream, 0.28)
    /** Anneau de focus clavier (3 px, secondaire). */
    readonly property color focusRing: secondary

    /** Verre : rayon d'un élément imbriqué concentrique à son parent (rayon parent moins marge). */
    function inner(outer, pad) { return Math.max(2, outer - pad); }
    /** Niveaux de « vibrancy » du texte : principal, secondaire, tertiaire (plus lisibles qu'un gris fixe sur un fond translucide). */
    readonly property color label1: Theme.cream
    readonly property color label2: Qt.alpha(Theme.cream, liquid ? 0.86 : 0.70)
    readonly property color label3: Qt.alpha(Theme.cream, liquid ? 0.68 : 0.50)
    /** Couleur moyenne de la bande haute du fond d'écran : teinte légèrement le verre liquide (cartes sous l'île). */
    property color wallTop: "#808080"
    /** Décalage horizontal de l'ombre selon la place sur l'écran (lumière au centre en haut) : -1 gauche … 1 droite. */
    function lightSide(x, screenW) { return screenW > 0 ? Math.max(-1, Math.min(1, (x / screenW - 0.5) * 2)) : 0; }

    /** Couches d'état M3 : survol 8 %, appui et focus 12 % de la couleur du contenu. */
    readonly property real stHover: 0.08
    readonly property real stPress: 0.12
    function stateLayer(base, hovered, pressed) {
        return Qt.alpha(base, pressed ? stPress : hovered ? stHover : 0);
    }
    /** Élévation par la teinte (M3) : plus la surface est haute, plus elle est claire, au lieu d'une ombre plus forte. Niveaux 0 à 5 ; Glass : le fond de la carte, inchangé. */
    function elev(level) {
        var k = [0, 0.05, 0.08, 0.11, 0.12, 0.14][Math.max(0, Math.min(5, level))] * reliefK;
        return Qt.tint(Theme.cardTop, Qt.alpha(Theme.cream, k));
    }
    /** Fond (haut/bas du dégradé) des bulles et cartes : niveau 1 en Material, verre de l'île en Glass. */
    /** Noir profond : les bulles prennent exactement le noir de la pastille de l'île (au lieu d'un cran d'élévation plus clair). */
    readonly property color fillTop: material ? (Theme.deep ? Theme.cardTop : elev(1)) : Qt.alpha(Theme.cardTop, fillAlpha)
    readonly property color fillBot: material ? (Theme.deep ? Theme.cardTop : elev(1)) : Qt.alpha(Theme.cardBot, fillAlpha)
    /** Fond des CARTES (haut / bas du dégradé), même formule que CardFrame : plancher d'opacité de 60 % pour rester lisible, et en verre liquide un voile de la couleur du haut du fond d'écran. Les cartes écrites à la main (centre de contrôle, aperçu des bureaux, alertes…) l'utilisent pour avoir le même verre que celles qui passent par CardFrame. Material : fillTop / fillBot. */
    readonly property color cardGlassTop: material ? fillTop : (liquid ? veil(Theme.cardTop, wallCardColor, 0.10, cardAlpha, 0.05) : Qt.alpha(Theme.cardTop, Math.max(fillAlpha, 0.6)))
    readonly property color cardGlassBot: material ? fillBot : (liquid ? veil(Theme.cardBot, wallCardColor, 0.06, cardAlpha, 0) : Qt.alpha(Theme.cardBot, Math.max(fillAlpha, 0.6)))
    /** Fond de la PILULE, des bulles et des capsules (niveau d'opacité de l'île, sans plancher) : en verre liquide il reçoit le même voile (noir éclairci + couleur du haut du fond d'écran + pointe d'accent) que les cartes, pour que pilule, bulles et cartes aient la même teinte. Hors verre liquide : fillTop / fillBot. */
    readonly property color glassTop: liquid ? veil(Theme.cardTop, wallTop, 0.10, fillAlpha, 0.05) : fillTop
    readonly property color glassBot: liquid ? veil(Theme.cardBot, wallTop, 0.06, fillAlpha, 0) : fillBot
    /** Opacité des CARTES en verre liquide : celle de la zone haut-centre du fond (là où elles s'ouvrent), jamais sous 52 % : une fenêtre claire passant derrière ne doit pas rendre le texte illisible. */
    readonly property real cardVeilAlpha: Math.max(0.52, glassAlpha(wallCard))
    readonly property real cardAlpha: liquid && Flags.opaqueIsland ? 1 : cardVeilAlpha
    /** Carte ouverte d'un dock de coin : même verre que les cartes, plein si ce dock est réglé sur « Opaque » (indépendant de l'île). */
    function cornerGlass(solid, bottom) { return veil(bottom ? Theme.cardBot : Theme.cardTop, wallCardColor, bottom ? 0.06 : 0.10, solid ? 1 : cardVeilAlpha, bottom ? 0 : 0.05); }
    /** Voile du DOCK (bas de l'écran) : la teinte et la luminosité de la bande basse du fond, pas celles du haut. */
    readonly property real dockAlpha: Math.max(0.5, glassAlpha(wallBot))
    readonly property color dockGlassTop: material ? fillTop : veil(Theme.cardTop, wallBotColor, 0.10, dockAlpha, 0.05)
    readonly property color dockGlassBot: material ? fillBot : veil(Theme.cardBot, wallBotColor, 0.06, dockAlpha, 0)

    /** Opacité du voile du verre liquide derrière une zone du fond d'écran dont la luminosité HAUTE (90e centile après flou, pas la moyenne : une carte s'ouvre sur le ciel, pas sur la moyenne de l'image) vaut `lum` : le réglage de l'utilisateur sur fond sombre, relevé au seuil de lisibilité (needAlpha, + 10 points car le voile de l'île est plus clair qu'un fond de terminal et que le texte y est plus fin) sur fond clair. Plancher 32 % : le flou Hyprland ignore les calques sous 30 % d'opacité (ignore_alpha). Jamais en dessous du réglage de l'utilisateur. Mesuré le 12/12/2026 : sur le fond le plus clair, l'ancienne formule (moyenne de la zone) laissait 3,1:1 sur les dates du calendrier. */
    function glassAlpha(lum) { return Math.min(0.92, Math.max(0.32, Flags.pillOpacity, needAlpha(lum) + 0.10)); }
    /** Couleur du voile du verre liquide : le noir de l'île un peu éclairci (un verre dépoli n'est pas noir ; `lift` éclaircit encore le haut, qui capte la lumière), teinté par la couleur du fond d'écran derrière (`zone`, `k` ≈ 6 à 10 %) et d'une pointe de l'accent matugen (4 %), à l'opacité `a`. Les couleurs sont mélangées OPAQUES puis l'opacité est posée à la fin : Qt.tint additionnerait les opacités. */
    function veil(base, zone, k, a, lift) {
        // Zone claire du fond (luminance de sa couleur moyenne) : le texte de l'île est clair, donc le voile doit rester sombre derrière lui.
        // On retire peu à peu l'éclaircissement (crème + teinte du fond) : 0 sous 30 % de luminosité, au maximum (−75 % / −60 %) à partir de 65 %.
        // Mesuré le 12/12/2026 : sur le fond le plus clair, le voile « éclairci » donnait 3,3:1 sur les dates du calendrier.
        var zl = 0.2126 * zone.r + 0.7152 * zone.g + 0.0722 * zone.b;
        var br = Math.max(0, Math.min(1, (zl - 0.30) / 0.35));
        var b = Qt.rgba(base.r, base.g, base.b, 1);
        b = Qt.tint(b, Qt.alpha(Theme.cream, (0.05 + lift) * (1 - 0.75 * br)));
        b = Qt.tint(b, Qt.alpha(zone, k * (1 - 0.6 * br)));
        b = Qt.tint(b, Qt.alpha(Theme.vermLit, 0.04));
        return Qt.alpha(b, a);
    }
    /** Ombre des cartes : discrète en Material (la teinte porte l'élévation). */
    readonly property real shadowK: material ? 0.5 : 1

    /** Luminosité moyenne du fond d'écran (0 sombre … 1 clair), relue à chaque changement de fond (Pillow, moyenne sur 1×1 ; les fonds vidéo sont ignorés). */
    property real wallLum: 0.5
    /** Luminosité moyenne du CENTRE du fond d'écran (là où s'ouvrent les fenêtres) : elle peut être bien plus haute que la moyenne (ciel, nuages). */
    property real wallMid: 0.5
    Behavior on wallMid { NumberAnimation { duration: Motion.ms(600) } }
    /** Opacité du verre de l'île : le réglage de l'utilisateur (Flags.pillOpacity), relevé jusqu'à +25 points en verre liquide quand le fond d'écran gêne la lecture (fond clair sous un verre sombre, fond sombre sous un verre clair). Sans effet en Material. */
    readonly property real baseAlpha: liquid ? glassAlpha(wallTopLum) : Flags.pillOpacity
    readonly property real fillAlpha: liquid && Flags.opaqueIsland ? 1 : baseAlpha
    Behavior on wallLum { NumberAnimation { duration: Motion.ms(600) } }
    /** Luminosité du fond d'écran par zone (verre liquide) : bande haute (pilule, bulles, capsules), zone haut-centre (cartes qui s'ouvrent sous l'île), bande basse (dock) + couleurs moyennes de ces deux dernières. */
    property real wallTopLum: 0.5
    property real wallCard: 0.5
    property real wallBot: 0.5
    /** Luminosité « haute » du fond (90e centile après flou) : ce que le flou du compositeur peut mettre de plus clair derrière une fenêtre. Sert au seuil de lisibilité des fenêtres (needAlpha). */
    property real wallHi: 0.5
    Behavior on wallHi { NumberAnimation { duration: Motion.ms(600) } }
    property color wallCardColor: "#808080"
    property color wallBotColor: "#808080"
    Behavior on wallTopLum { NumberAnimation { duration: Motion.ms(600) } }
    Behavior on wallCard { NumberAnimation { duration: Motion.ms(600) } }
    Behavior on wallBot { NumberAnimation { duration: Motion.ms(600) } }
    /** Analyse d'un fond d'écran (Pillow), une valeur par ligne : luminosité moyenne, couleur de la bande haute, luminosité du centre, puis (verre liquide par zone) luminosité de la bande haute, couleur et luminosité de la zone des cartes (haut-centre), couleur et luminosité de la bande basse. */
    readonly property string lumScript: "import sys\nfrom PIL import Image\nim = Image.open(sys.argv[1]).convert('RGB')\nim.thumbnail((480, 480))\ng = im.convert('L')\nw, h = im.size\ndef lum(b):\n    return g.crop(b).resize((1, 1), Image.BOX).getpixel((0, 0)) / 255\ndef col(b):\n    r, gg, bb = im.crop(b).resize((1, 1), Image.BOX).getpixel((0, 0))\n    return '#%02x%02x%02x' % (r, gg, bb)\nband = max(1, h // 6)\ntop = (0, 0, w, band)\nbot = (0, h - band, w, h)\ncard = (int(w * 0.25), 0, int(w * 0.75), max(1, h // 2))\nmid = (int(w * 0.3), int(h * 0.2), int(w * 0.7), int(h * 0.8))\nfrom PIL import ImageFilter\ngb = g.resize((96, 54), Image.BOX).filter(ImageFilter.GaussianBlur(2))\ndef hi(b):\n    sx, sy = 96 / w, 54 / h\n    x0, y0 = int(b[0] * sx), int(b[1] * sy)\n    d = sorted(gb.crop((x0, y0, max(x0 + 1, int(b[2] * sx)), max(y0 + 1, int(b[3] * sy)))).tobytes())\n    return d[int(len(d) * 0.9)] / 255\ncardhi = (int(w * 0.3), 0, int(w * 0.7), max(1, int(h * 0.35)))\nprint(lum((0, 0, w, h)))\nprint(col(top))\nprint(lum(mid))\nprint(hi(top))\nprint(col(card))\nprint(hi(cardhi))\nprint(col(bot))\nprint(hi(bot))\nprint(hi((0, 0, w, h)))"
    Process {
        id: lumProc
        property string file: ""
        // Démarré par ui.analyse() : la commande est posée AVANT `running` (avec un binding `running: file.length > 0`, le processus partait
        // avec l'ancien `command`, donc un chemin vide : FileNotFoundError, puis chaque analyse lisait le fond précédent).
        stdout: StdioCollector {
            onStreamFinished: {
                var ls = this.text.trim().split("\n");
                var v = parseFloat(ls[0]);
                if (!isNaN(v)) ui.wallLum = Math.max(0, Math.min(1, v));
                if (ls.length > 1 && /^#[0-9a-f]{6}$/i.test(ls[1])) ui.wallTop = ls[1];
                var mid = ls.length > 2 ? parseFloat(ls[2]) : NaN;
                if (!isNaN(mid)) ui.wallMid = Math.max(0, Math.min(1, mid));
                var tl = ls.length > 3 ? parseFloat(ls[3]) : NaN;
                if (!isNaN(tl)) ui.wallTopLum = Math.max(0, Math.min(1, tl));
                if (ls.length > 4 && /^#[0-9a-f]{6}$/i.test(ls[4])) ui.wallCardColor = ls[4];
                var cl = ls.length > 5 ? parseFloat(ls[5]) : NaN;
                if (!isNaN(cl)) ui.wallCard = Math.max(0, Math.min(1, cl));
                if (ls.length > 6 && /^#[0-9a-f]{6}$/i.test(ls[6])) ui.wallBotColor = ls[6];
                var bl = ls.length > 7 ? parseFloat(ls[7]) : NaN;
                if (!isNaN(bl)) ui.wallBot = Math.max(0, Math.min(1, bl));
                var hi = ls.length > 8 ? parseFloat(ls[8]) : NaN;
                if (!isNaN(hi)) ui.wallHi = Math.max(0, Math.min(1, hi));
                console.log("[verre] analyse du fond : " + ls.join(" | "));
            }
        }
        onExited: {
            if (ui.wallQueued.length > 0) { var q = ui.wallQueued; ui.wallQueued = ""; Qt.callLater(function () { ui.analyse(q); }); }
        }
    }
    /** Fond d'écran à analyser s'il en arrive un second pendant qu'une analyse tourne. */
    property string wallQueued: ""
    function analyse(f) {
        if (f.length === 0) return;
        if (lumProc.running) { wallQueued = f; return; }
        lumProc.file = f;
        lumProc.command = ["python3", "-I", "-c", ui.lumScript, f];
        lumProc.running = true;
    }
    /** Fond affiché, relu directement dans le fichier d'état de wallpaper.sh, au démarrage et à chaque changement. `Walls.current` n'est rempli qu'à l'ouverture du sélecteur de fonds ou de la page Fond : sans cette lecture, la luminosité et la teinte du fond restaient à leurs valeurs par défaut (gris moyen) après chaque redémarrage de l'île, et le verre ne s'adaptait pas tant qu'on ne touchait pas au fond. */
    FileView {
        path: Walls.stateFile
        watchChanges: true
        printErrors: false
        onFileChanged: reload()
        onLoaded: ui.analyse(text().trim())
    }
    Connections {
        target: Walls
        function onCurrentChanged() { ui.analyse(Walls.current); }
    }
    Component.onCompleted: ui.analyse(Walls.current)

    /** Fenêtres : même base que Thunar mais plus translucide (fond à 28 % + flou) avec l'opacité de l'île à 45 % ; le curseur d'opacité les rend plus ou moins translucides. */
    /** Opacité EFFECTIVE minimale d'un fond translucide pour que le texte reste lisible, selon la luminosité haute du fond d'écran k (0..1) : texte secondaire ≥ 3:1, principal ≥ 7:1 (mesures du 12/12/2026 sur écran virtuel, mêmes valeurs que island-surface.py pour kitty et Thunar). Valable avec `xray` : le flou ne voit que le fond d'écran. */
    function needAlpha(k) {
        var t = [[0, 0.34], [0.25, 0.37], [0.5, 0.62], [0.75, 0.73], [1, 0.86]];
        k = Math.max(0, Math.min(1, k));
        for (var i = 1; i < t.length; i++)
            if (k <= t[i][0]) return t[i - 1][1] + (t[i][1] - t[i - 1][1]) * (k - t[i - 1][0]) / (t[i][0] - t[i - 1][0]);
        return t[t.length - 1][1];
    }
    /** Opacité des applis en verre liquide : la MÊME pour le terminal (kitty), Thunar, les fenêtres de l'île (Réglages, etc.) : 72 %, relevée au seuil de lisibilité du fond d'écran (needAlpha) ou par le curseur d'opacité de l'île, jamais en dessous. Même formule dans island-surface.py (kitty et Thunar). Une fenêtre n'a qu'UNE couche de fond (Réglages : fenêtre transparente + panneau setBg ; les autres : la couleur de la fenêtre), donc cette valeur est l'opacité visible. */
    readonly property real appAlpha: liquid ? Math.min(0.95, Math.max(0.72, needAlpha(wallHi), 0.72 + 0.8 * (Flags.pillOpacity - 0.45))) : 1
    readonly property real winAlpha: appAlpha
    readonly property color winFill: liquid ? Qt.alpha(Theme.dyn ? Qt.tint(Dyn.surface, Qt.alpha(Theme.vermLit, 0.05)) : Theme.cardBot, winAlpha) : surface
    /** Couleur de fond des FloatingWindow (shell.qml) : jamais tout à fait opaque. Une surface créée avec un fond opaque (île démarrée en Material) n'a pas de canal alpha : après un passage en Glass, Hyprland ne la floute plus et la fenêtre devient quasi transparente. */
    readonly property color winWindow: Qt.alpha(winFill, Math.min(winFill.a, 0.996))
    readonly property color winTop: material ? surface : (liquid ? Qt.rgba(1, 1, 1, 0.06) : Theme.cardTop)
    readonly property color winBot: material ? surface : (liquid ? Qt.rgba(1, 1, 1, 0.015) : Theme.cardBot)
    readonly property color cardBotFill: liquid ? Qt.rgba(1, 1, 1, 0.035) : (flat ? card : Qt.darker(Theme.cardTop, 1.07))
    readonly property color cardRim: liquid ? (Qt.rgba(1, 1, 1, 0.08)) : Theme.border
    /** Material : facteur d'intensité du voile tonal (Réglages › Apparence › Intensité du fond). */
    readonly property real depthK: [0.65, 1, 1.45][Math.max(0, Math.min(2, Flags.materialDepth))] * (Theme.deep ? 0.6 : 1)
    /** Relief des surfaces (cartes, menus, fenêtres) : aucun en « Noir profond », tout est en noir pur ; les contrôles gardent leur voile (depthK). */
    readonly property real reliefK: Theme.deep ? 0 : depthK
    /** Contrôles (boutons, menus, pastilles) : Material = remplissage tonal sans contour ; Glass = contour fin. */
    /** Champs de saisie : Material = remplissage tonal arrondi sans contour ; Glass = fond sombre à contour fin. */
    readonly property color field: material ? Qt.alpha(Theme.cream, 0.13 * depthK) : (liquid ? (Qt.rgba(0, 0, 0, 0.22)) : Theme.cardBot)
    readonly property int rField: material ? 14 : 8
    /** Texte discret : un cran plus lisible en verre liquide (fond translucide). */
    readonly property color faintText: liquid ? Theme.subtle : Theme.faint
    readonly property color tonal: Qt.alpha(Theme.cream, 0.10 * depthK)
    readonly property color tonalHover: Qt.alpha(Theme.cream, 0.17 * depthK)
    readonly property color card: material ? Qt.tint(Theme.cardTop, Qt.alpha(Theme.cream, 0.07 * reliefK)) : (liquid ? Qt.rgba(1, 1, 1, 0.085) : Theme.cardTop)
    readonly property color popup: material ? Qt.tint(Theme.cardTop, Qt.alpha(Theme.cream, 0.12 * reliefK)) : Theme.cardTop

    /** Contrôles « épais » (curseurs à poignée, pastilles d'icônes, tuiles) : Material et verre liquide partagent la même géométrie ; la couleur et la poignée diffèrent. */
    readonly property bool bold: material || liquid

    /** ── Couleurs communes des tuiles (générées par matugen / pywal) : tuile Wi-Fi active, tuiles VPN / pays / profils,
     *  ligne survolée du lanceur, tuiles Homepage, pastilles de l'OSD et remplissage des curseurs utilisent les mêmes.
     *  Material : aplats ; verre liquide : verre teinté translucide avec liseré clair ; Glass sans verre liquide : d'origine. */
    readonly property color tileOn: material ? Theme.vermDeep : (liquid ? Qt.alpha(Theme.vermLit, 0.36) : Qt.alpha(Qt.darker(Theme.vermLit, 1.6), 0.32))
    readonly property color tileOnHover: material ? Qt.lighter(Theme.vermDeep, 1.1) : (liquid ? Qt.alpha(Theme.vermLit, 0.48) : Qt.alpha(Qt.darker(Theme.vermLit, 1.6), 0.42))
    readonly property color tileOff: material ? Qt.alpha(Theme.cream, 0.07) : (liquid ? Qt.rgba(1, 1, 1, 0.07) : Qt.alpha(Theme.tileBg, 0.55))
    readonly property color tileOffHover: material ? Qt.alpha(Theme.cream, 0.10) : (liquid ? Qt.rgba(1, 1, 1, 0.13) : Qt.alpha(Theme.tileBg, 0.75))
    /** Fond d'un élément posé SUR le verre (ligne de liste, puce, bouton, pastille d'icône) à l'intensité `a` (0 à 1) : la dalle sombre `tileBg` en Material, et en verre liquide un voile CLAIR (un élément imbriqué dans un verre est plus clair que lui, jamais une dalle plus sombre). `slab(1)` ≈ 17 % de blanc, `slab(0.4)` ≈ 9 %. À préférer à `Qt.alpha(Theme.tileBg, a)`. */
    function slab(a) { return liquid ? Qt.rgba(1, 1, 1, Math.min(0.2, 0.04 + 0.13 * a)) : Qt.alpha(Theme.tileBg, a); }
    readonly property color tileOnEdge: liquid ? Qt.rgba(1, 1, 1, 0.42) : Qt.alpha(Theme.vermLit, 0.35)
    readonly property color tileEdge: liquid ? Qt.rgba(1, 1, 1, 0.16) : Theme.frameBorder
    /** Texte posé sur une tuile active. */
    readonly property color tileOnText: material ? activeText : Theme.cream
    /** Piste des curseurs (partie non remplie). */
    readonly property color trackColor: material ? Qt.alpha(Theme.cream, 0.14) : (liquid ? Qt.rgba(1, 1, 1, 0.16) : Theme.threadBg)
    /** Pastille derrière une icône (listes de l'île, boutons d'en-tête). */
    readonly property color badge: material ? Qt.alpha(Theme.vermLit, 0.18) : Qt.rgba(1, 1, 1, 0.10)
    readonly property color badgeHover: material ? Qt.alpha(Theme.vermLit, 0.30) : Qt.rgba(1, 1, 1, 0.20)
    /** Remplissage et poignée des curseurs : en Material, exactement la couleur des tuiles actives ; sinon l'accent clair. */
    readonly property color sliderFill: material ? tileOn : Theme.vermLit

    /** États « activé » : conteneur primaire matugen (plus profond et plus sombre que l'accent clair), texte clair par-dessus. */
    readonly property color activeFill: Theme.vermDeep
    /** Bouton activé (nuit, ne pas déranger, Wi-Fi…) : bleu de la palette du fond d'écran, en foncé et opaque. */
    readonly property color deepOn: Qt.darker(Theme.vermDeep, 1.5)
    /** Texte sur le remplissage actif : clair sur fond foncé, sombre sur fond clair (contraste garanti en thème clair comme sombre). */
    readonly property color activeText: Theme.vermDeep.hslLightness < 0.55 ? "#ffffff" : "#1d1814"

    /** Fenêtre Réglages. Material : fond plus sombre que les autres fenêtres, cartes tonales sans contour, grands arrondis. Verre liquide : cartes de verre à liseré spéculaire. */
    readonly property color setBg: material ? Qt.darker(surface, 1.35) : winFill
    readonly property color setCard: material ? Qt.tint(setBg, Qt.alpha(Theme.cream, 0.08 * reliefK)) : card
    readonly property int rGroup: material ? 24 : 16
    readonly property int rowMin: material ? 54 : 44
    readonly property int pageGap: material ? 26 : 18
    readonly property int groupGap: material ? 12 : 8
    readonly property int rCard: 16
    readonly property int rRow: 12
    readonly property int rCtl: 14

    /** Page et catégorie affichées (posées par ReglagesPanel). */
    property string section: ""
    property string cat: ""
    /** La page affichée est une page « avancée » (sous la ligne Avancé de sa catégorie) : ses groupes ne portent plus d'étiquette. */

    /** Une teinte par catégorie, décalée à partir de l'accent matugen (Theme.vermLit) :
     *  la palette change avec le fond d'écran, les catégories restent distinguables. */
    readonly property var hueShift: ({ "": 0.0, style: 0.0, ile: 0.16, appareil: 0.32, secu: 0.50, bureau: 0.66, systeme: 0.83, outils: 0.66 })
    function colorOf(c) {
        var b = Theme.vermLit;
        if (!Flags.categoryColors) return b;
        var h = (b.hslHue + (hueShift[c] !== undefined ? hueShift[c] : 0)) % 1;
        // Thème clair : teintes plus sombres et plus saturées pour rester lisibles sur les cartes claires.
        var l = Math.max(0.58, Math.min(0.7, b.hslLightness));
        var sat = Math.max(0.42, Math.min(0.7, b.hslSaturation));
        return Qt.hsla(h < 0 ? h + 1 : h, sat, l, 1);
    }
    readonly property color accent: colorOf(cat)

    // ── Teintes par type de contenu ───────────────────────────────────
    /** Décalage de teinte (0 à 1) par type de contenu (presse-papier, fichiers, liens…), à partir de l'accent matugen comme colorOf() pour les catégories de Réglages. */
    readonly property var kindHue: ({ url: 0.0, link: 0.0, folder: 0.12, doc: 0.22, magnet: 0.18, code: 0.34, command: 0.34, date: 0.45, audio: 0.5, video: 0.62, image: 0.78, archive: 0.9 })
    /** Couleur d'accent décalée de `shift` en teinte ; clarté et saturation bornées pour rester lisibles. `force` : ignore « Couleurs par catégorie ». */
    function tintAt(shift, force) {
        var b = Theme.vermLit;
        if (!force && !Flags.categoryColors) return b;
        var h = (accHue + shift) % 1;
        var l = Math.max(0.58, Math.min(0.7, b.hslLightness));
        var sat = Math.max(0.42, Math.min(0.7, b.hslSaturation));
        return Qt.hsla(h < 0 ? h + 1 : h, sat, l, 1);
    }
    /** Teinte d'un type de contenu (« text » et inconnus : transparente = tuile neutre). */
    function kindTint(k) { var h = kindHue[k]; return h === undefined ? "transparent" : tintAt(h, false); }
    /** Teinte stable tirée d'un texte (monogramme des applis sans icône) : toujours variée, même sans couleurs par catégorie. */
    function seedTint(str) {
        var h = 7;
        str = String(str || "");
        for (var i = 0; i < str.length; i++) h = (h * 31 + str.charCodeAt(i)) % 997;
        return tintAt((h % 100) / 100, true);
    }

    // ── Groupes pliés ─────────────────────────────────────────────────
    property var folds: ({})
    property bool ready: false
    readonly property string foldPath: (Quickshell.env("XDG_STATE_HOME") || (Quickshell.env("HOME") + "/.local/state")) + "/dynamique-island/reglages-folds.json"

    function foldOf(key, dflt) { return folds[key] !== undefined ? folds[key] : dflt; }
    function setFold(key, v) {
        if (!ui.ready || folds[key] === v) return;
        var o = Object.assign({}, folds);
        o[key] = v;
        folds = o;
        foldFile.setText(JSON.stringify(o));
    }

    FileView {
        id: foldFile
        path: ui.foldPath
        blockLoading: true
        atomicWrites: true
        printErrors: false
        onLoaded: { try { ui.folds = JSON.parse(text()); } catch (e) {} ui.ready = true; }
        onLoadFailed: ui.ready = true
    }
}
