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
hl.curve("smooth_in",      { type = "bezier", points = { {0.55, 0.0},  {1.0,  1.0}  } })
hl.curve("smooth_out",     { type = "bezier", points = { {0.0,  0.0},  {0.35, 1.0}  } })
hl.curve("smooth_step",    { type = "bezier", points = { {0.20, 0.9},  {0.25, 1.0}  } })
hl.curve("ease_out_quint", { type = "bezier", points = { {0.23, 1.0},  {0.32, 1.0}  } })

hl.config({ animations = { enabled = true } })

hl.animation({ leaf = "windows",          enabled = true, speed = 3,   bezier = "smooth_step" })
hl.animation({ leaf = "windowsIn",        enabled = true, speed = 2.4, bezier = "smooth_out", style = "slide bottom" })
hl.animation({ leaf = "windowsOut",       enabled = true, speed = 1.8, bezier = "smooth_in",      style = "slide top" })
hl.animation({ leaf = "windowsMove",      enabled = true, speed = 3,   bezier = "smooth_out" })
hl.animation({ leaf = "workspaces",     enabled = true, speed = 3.2, bezier = "smooth_out", style = "slide" })
hl.animation({ leaf = "workspacesIn",   enabled = true, speed = 3.2, bezier = "smooth_out", style = "slide" })
hl.animation({ leaf = "workspacesOut",  enabled = true, speed = 3.2, bezier = "smooth_out", style = "slide" })
hl.animation({ leaf = "specialWorkspaceIn",  enabled = true, speed = 2.6, bezier = "smooth_out", style = "slidefadevert 12%" })
hl.animation({ leaf = "specialWorkspaceOut", enabled = true, speed = 2.2, bezier = "smooth_in",      style = "slidefadevert 12%" })
hl.animation({ leaf = "border",           enabled = true, speed = 2.5, bezier = "ease_out_quint" })
hl.animation({ leaf = "fade",             enabled = true, speed = 2.4, bezier = "smooth_in" })
hl.animation({ leaf = "fadeIn",           enabled = true, speed = 2.4, bezier = "ease_out_quint" })
hl.animation({ leaf = "fadeOut",          enabled = true, speed = 1.8, bezier = "smooth_in" })
hl.animation({ leaf = "fadeDim",          enabled = true, speed = 2.4, bezier = "smooth_out" })
hl.animation({ leaf = "layers",           enabled = true, speed = 2.4, bezier = "smooth_out" })
hl.animation({ leaf = "layersIn",         enabled = true, speed = 2.4, bezier = "smooth_out", style = "slide" })
hl.animation({ leaf = "layersOut",        enabled = true, speed = 1.8, bezier = "smooth_in",  style = "slide" })

-- Décorations
hl.config({
    decoration = {
        rounding              = 10,
        rounding_power        = 2.0,
        border_part_of_window = true,

        active_opacity   = 1.0,
        inactive_opacity = 1.0,
        dim_inactive     = true,
        dim_strength     = 0.12,

        shadow = {
            enabled      = true,
            range        = 8,
            render_power = 2,
            color        = "rgba(0f060fcc)",
        },

        -- Glow interne (0.56+), calé sur les couleurs pywal comme les bordures.
        -- Les couleurs ci-dessous ne sont qu'un FALLBACK tant que pywal n'a pas
        -- encore tourné ; generate-hyprland-colors.sh les écrase avec le même
        -- dégradé accent1/accent2 que active_border juste en dessous.
        glow = {
            enabled        = true,
            range          = 10,
            render_power   = 3,
            color          = { colors = { "rgba(6c2b56ff)", "rgba(6c2b56ff)" }, angle = 45 },
            color_inactive = { colors = { "rgba(0b121a00)" }, angle = 0 },
        },

        blur = {
            enabled           = true,
            size              = 14,
            -- 3 passes : le coût du blur est ~linéaire en passes (2 = plus léger sur
            -- batterie, rendu un peu moins doux). Le mode batterie qui le baissait
            -- automatiquement (battery-mode.lua) a été supprimé.
            passes            = 3,
            new_optimizations = true,
            vibrancy          = 0.75,
            noise             = 0.012,
            contrast          = 1.02,
            brightness        = 1.0,
            ignore_opacity    = true,
            -- xray : le flou d'une fenêtre flottante ignore les fenêtres tuilées dessous (il ne voit que le fond d'écran). Lisibilité
            -- d'abord : sans lui, une page blanche derrière un terminal ou une carte de l'île laissait passer le blanc à travers
            -- le verre (texte secondaire à 2:1). Les calques de l'île ont la même règle (windowrules.lua).
            xray              = true,
        },
    },
})

-- Gestion des couleurs désactivée : sur cet écran SDR, un navigateur en plein écran déclenchait un « Modesetting » complet de la
-- sortie (écran noir un instant, parfois plus), à cause du protocole color-management (wide color gamut). Voir aussi bitdepth.
hl.config({ render = { cm_enabled = false } })

-- Layout dwindle
hl.config({
    dwindle = {
        preserve_split = true,
        smart_split    = false,
        smart_resizing = true,
        force_split    = 2,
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
        gaps_out    = 15,
        border_size = 2,

        col = {
            active_border   = "rgba(6c2b56ff)",
            inactive_border = "rgba(0b121a00)",
        },

        resize_on_border = false,
        allow_tearing    = false,
        layout           = "dwindle",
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
        chunk()
    end
end
