-- APPARENCE VISUELLE

-- Animations : réglées dans Réglages › Fenêtres › Animations (hypr-look-set.py réécrit
-- les lignes hl.animation ci-dessous : vitesse, courbe, style d'ouverture/fermeture,
-- bureaux, scratchpads, couches). Les calques de l'île n'en font pas (voir
-- windowrules.lua : ils s'animent eux-mêmes). Courbes :
--   ease_out_quint : départ vif, arrivée très amortie (apparitions, bureaux)
--   smooth_in      : accélère vers la fin (disparitions)
--   smooth_step    : déplacements et redimensionnements de fenêtres
--   smooth_out     : coupe sèche (ambiance « vif »)
--   over_shoot     : léger rebond (ambiance « rebond » uniquement)
-- bezier = name, x1, y1, x2, y2  →  points = {{x1, y1}, {x2, y2}}
hl.curve("over_shoot",     { type = "bezier", points = { {0.05, 0.9},  {0.1,  1.08} } })
-- smooth_in et ease_out_quint = courbes « emphasized accelerate / decelerate » de Material 3 (Android) depuis le 22/12/2026
-- (avant : 0.55,0,1,1 et 0.23,1,0.32,1). Noms gardés : Réglages › Animations s'y réfère.
hl.curve("smooth_in",      { type = "bezier", points = { {0.55, 0.0},  {1.0,  1.0}  } })
hl.curve("smooth_out",     { type = "bezier", points = { {0.0,  0.0},  {0.35, 1.0}  } })
hl.curve("smooth_step",    { type = "bezier", points = { {0.20, 0.9},  {0.25, 1.0}  } })
hl.curve("ease_out_quint", { type = "bezier", points = { {0.23, 1.0},  {0.32, 1.0}  } })

-- Ressort (Hyprland ≥ 0.55) : arrivée naturelle avec un très léger dépassement. Réglages › Fenêtres › Animations › « Ressort ».
-- Amortissement 0,9 (ressort « spatial » de Material 3 Expressive, Android) : à peine un dépassement. Avant le 22/12/2026 :
-- damping 24.21 (≈ 0,78, rebond visible). damping = 0,9 × 2 × √(stiffness × mass).
hl.curve("ressort", { type = "spring", mass = 1, stiffness = 238.12, damping = 24.69 })

hl.config({ animations = { enabled = true } })

hl.animation({ leaf = "windows",          enabled = true, speed = 3,   spring = "ressort" })
hl.animation({ leaf = "windowsIn",        enabled = true, speed = 2.4, spring = "ressort", style = "popin 92%" })
hl.animation({ leaf = "windowsOut",       enabled = true, speed = 1.8, bezier = "smooth_in",      style = "popin 94%" })
hl.animation({ leaf = "windowsMove",      enabled = true, speed = 3,   spring = "ressort" })
hl.animation({ leaf = "workspaces",     enabled = true, speed = 3.2, spring = "ressort", style = "slidefade 12%" })
hl.animation({ leaf = "workspacesIn",   enabled = true, speed = 3.2, spring = "ressort", style = "slidefade 12%" })
hl.animation({ leaf = "workspacesOut",  enabled = true, speed = 3.2, spring = "ressort", style = "slidefade 12%" })
hl.animation({ leaf = "specialWorkspaceIn",  enabled = true, speed = 2.6, spring = "ressort", style = "slidefadevert 12%" })
hl.animation({ leaf = "specialWorkspaceOut", enabled = true, speed = 2.2, bezier = "smooth_in",      style = "slidefadevert 12%" })
hl.animation({ leaf = "border",           enabled = true, speed = 2.5, bezier = "ease_out_quint" })
hl.animation({ leaf = "fade",             enabled = true, speed = 2.4, bezier = "smooth_in" })
hl.animation({ leaf = "fadeIn",           enabled = true, speed = 2.4, bezier = "ease_out_quint" })
hl.animation({ leaf = "fadeOut",          enabled = true, speed = 1.8, bezier = "smooth_in" })
hl.animation({ leaf = "fadeDim",          enabled = true, speed = 3.6, bezier = "smooth_out" })
hl.animation({ leaf = "layers",           enabled = true, speed = 2.4, bezier = "smooth_out" })
hl.animation({ leaf = "layersIn",         enabled = true, speed = 2.4, bezier = "smooth_out", style = "slide" })
hl.animation({ leaf = "layersOut",        enabled = true, speed = 1.8, bezier = "smooth_in",  style = "slide" })

-- Compléments (20/12/2026). Chaque feuille ci-dessous reprend une courbe déjà utilisée plus haut.
hl.curve("lineaire", { type = "bezier", points = { {0, 0}, {1, 1} } })
-- Dégradé de bordure qui tourne lentement. Coupé ici : generate-hyprland-colors.sh (runtime/pywal-colors.lua) l'active
-- seulement quand la bordure est un vrai dégradé (verre liquide) ; en Material la bordure est unie, la boucle ne servirait
-- qu'à redessiner l'écran en permanence.
hl.animation({ leaf = "borderangle",      enabled = false, speed = 40,  bezier = "lineaire",      style = "loop" })
-- Fondu quand une fenêtre en remplace une autre (onglets, groupes) et fondu des ombres : avant, ils commutaient d'un coup.
hl.animation({ leaf = "fadeSwitch",       enabled = true, speed = 2.4, bezier = "ease_out_quint" })
hl.animation({ leaf = "fadeShadow",       enabled = true, speed = 2.4, bezier = "ease_out_quint" })
-- Extinction / réveil de l'écran en douceur, et arrivée d'un écran branché (bascule étendu ↔ externe seul).
hl.animation({ leaf = "fadeDpms",         enabled = true, speed = 3,   bezier = "smooth_in" })
hl.animation({ leaf = "monitorAdded",     enabled = true, speed = 3,   spring = "ressort" })
-- Menus clic droit et listes déroulantes : fondu comme les autres éléments, au lieu de surgir d'un coup.
hl.animation({ leaf = "fadePopups",       enabled = true, speed = 2.2, bezier = "ease_out_quint" })
hl.animation({ leaf = "fadePopupsIn",     enabled = true, speed = 2.2, bezier = "ease_out_quint" })
hl.animation({ leaf = "fadePopupsOut",    enabled = true, speed = 1.6, bezier = "smooth_in" })
-- Zoom du curseur (Super+=, pincement à 3 doigts) : même ressort que les fenêtres.
hl.animation({ leaf = "zoomFactor",       enabled = true, speed = 3,   spring = "ressort" })

-- Décorations
hl.config({
    decoration = {
        rounding              = 16,
        rounding_power        = 2.5,
        border_part_of_window = true,

        active_opacity   = 1.0,
        inactive_opacity = 1.0,
        dim_inactive     = false,
        dim_strength     = 0.06,   -- doux : un changement de focus rapide ne fait plus « clignoter » l'écran
        dim_special      = 0.35,   -- bureau assombri derrière un scratchpad
        dim_around       = 0.45,   -- derrière les dialogues (règle dim_around de windowrules.lua)

        -- Fenêtres élastiques (effet « squish ») pendant les déplacements et redimensionnements, dans les deux styles
        -- (Material et verre liquide), et flou de mouvement (intégrés à Hyprland ≥ 0.57). Intensité 0.5 (0.2 se voyait à peine).
        wobble      = { enabled = true, intensity = 0.5 },
        motion_blur = { enabled = true, samples = 7 },

        shadow = {
            enabled        = true,
            range          = 30,
            render_power   = 3,
            offset         = "0 8",
            color          = "rgba(00000066)",
            color_inactive = "rgba(00000044)",
        },

        -- Glow interne (0.56+), calé sur les couleurs pywal comme les bordures.
        -- Les couleurs ci-dessous ne sont qu'un FALLBACK tant que pywal n'a pas
        -- encore tourné ; generate-hyprland-colors.sh les écrase avec le même
        -- dégradé accent1/accent2 que active_border juste en dessous.
        glow = {
            enabled        = true,
            range          = 12,
            render_power   = 3,
            color          = { colors = { "rgba(6c2b5655)", "rgba(6c2b5655)" }, angle = 45 },
            color_inactive = { colors = { "rgba(0b121a00)" }, angle = 0 },
        },

        blur = {
            enabled           = true,
            size              = 14,
            passes            = 3,
            new_optimizations = true,
            vibrancy          = 0.45,
            noise             = 0.012,
            contrast          = 1.02,
            brightness        = 0.8,
            ignore_opacity    = true,
            -- Menus (clic droit, listes déroulantes) : flous eux aussi, pour le verre des menus GTK (16/12/2026).
            popups            = true,
            popups_ignorealpha = 0.2,
            -- xray : le flou d'une fenêtre flottante ignore les fenêtres tuilées dessous (il ne voit que le fond d'écran). Lisibilité
            -- d'abord : sans lui, une page blanche derrière un terminal ou une carte de l'île laissait passer le blanc à travers
            -- le verre (texte secondaire à 2:1). Les calques de l'île ont la même règle (windowrules.lua).
            xray              = true,
            special           = true,   -- floute le bureau derrière un scratchpad
            variant           = "kawase",   -- givre en verre liquide, « kawase » (flou lisse) en Material ou en clarté « Lisible » : réécrit par glass-preset.sh
            -- Grain du givre (ignoré par les autres flous). Il ne se voit qu'avec un flou léger : au-delà de 8 px il disparaît.
            glass             = { refraction = 10, size = 16, roughness = 1.0 },
        },
    },
})

-- Curseur multi-écran : changer de bureau (clavier, geste) ramène le curseur sur l'écran du bureau choisi. Sans cela, avec
-- follow_mouse = 1, le curseur resté sur l'autre écran reprenait le focus dès qu'on le touchait.
hl.config({ cursor = { warp_on_change_workspace = 1 } })
-- Même chose quand le focus change d'écran au clavier (Super+Alt+flèches, Super+Maj+Tab) : le curseur suit (Hyprland 0.57 ; 22/12/2026).
hl.config({ cursor = { warp_on_monitor_change = 1 } })
-- Zoom net (Super+=, pincement à 3 doigts) : pixels non lissés, plus lisible pour déchiffrer un petit texte (22/12/2026).
hl.config({ cursor = { zoom_disable_aa = true } })

-- Layout scrolling (« Défilant » dans le sélecteur Super+Y) : colonnes d'une demi-largeur ; Super+; / Super+, les font passer
-- de 1/3 à 1/2, 2/3 puis pleine largeur (voir keybindings.lua).
hl.config({ scrolling = { column_width = 0.5, explicit_column_widths = "0.333, 0.5, 0.667, 1.0" } })

-- Gestion des couleurs désactivée : sur cet écran SDR, un navigateur en plein écran déclenchait un « Modesetting » complet de la
-- sortie (écran noir un instant, parfois plus), à cause du protocole color-management (wide color gamut). Voir aussi bitdepth.
hl.config({ render = { cm_enabled = false } })

-- Layout dwindle
hl.config({
    dwindle = {
        preserve_split = true,
        smart_split    = true,   -- le prochain split se fait du côté du curseur dans la fenêtre (demandé le 20/12/2026)
        smart_resizing = true,
        force_split    = 0,      -- 0 = suit la souris : avec 2 (toujours droite / bas), smart_split n'avait aucun effet
    },
})

-- Layout master
hl.config({
    master = {
        new_status  = "master",
        orientation = "left",
        mfact       = 0.55,
    },
})

-- Général
-- Les couleurs de bordure ci-dessous ne sont qu'un FALLBACK, utilisé tant que
-- pywal n'a pas encore généré de palette. Elles sont écrasées juste après par
-- runtime/pywal-colors.lua.
hl.config({
    general = {
        gaps_in     = 5,
        gaps_out    = 10,
        border_size = 3,

        col = {
            active_border   = "rgba(6c2b56ff)",
            inactive_border = "rgba(0b121a00)",
        },

        resize_on_border = false,
        allow_tearing    = false,
        layout           = "lua:grille",
    },
})

-- Fenêtres groupées : forme des onglets ici, couleur dans runtime/pywal-colors.lua (une couleur du fond d'écran distincte
-- de l'accent, pour reconnaître un groupe). Hauteur et police des onglets : Réglages › Fenêtres (comportement.lua).
hl.config({
    group = {
        col = {
            border_active   = "rgba(e8a0bfff)",
            border_inactive = "rgba(e8a0bf66)",
        },
        -- Titres sur des pastilles PLEINES (lisibles sur n'importe quel fond) : texte foncé sur la couleur du groupe pour
        -- l'onglet actif, texte clair sur fond sombre pour les autres.
        groupbar = {
            gradient_rounding   = 8,
            indicator_height    = 0,
            gaps_in             = 4,
            text_padding        = 8,
            text_color          = "rgba(101014ff)",
            text_color_inactive = "rgba(e6e6ecff)",
            font_weight_active  = "bold",
            -- Groupe d'une seule fenêtre : pas de barre d'onglets inutile (Hyprland 0.56 ; 22/12/2026).
            disable_when_only   = true,
            -- Onglets en verre flouté, comme le reste en verre liquide (sans effet visible sur les pastilles opaques de Material).
            blur                = true,
            col = {
                active   = "rgba(e8a0bfff)",
                inactive = "rgba(1c1c1df0)",
            },
        },
    },
})

-- Bordures pywal, accordées au wallpaper courant.
-- Généré par Scripts/pywal/generate-hyprland-colors.sh, chargé ici pour que
-- les couleurs survivent à un « hyprctl reload » (même principe que
-- l'état des écrans de la session). Absent au premier boot → fallback.
do
    local pywalColorsFile = os.getenv("HOME") .. "/.config/hypr/configs/runtime/pywal-colors.lua"
    local chunk = loadfile(pywalColorsFile)
    if chunk then
        pcall(chunk)
    end
end
