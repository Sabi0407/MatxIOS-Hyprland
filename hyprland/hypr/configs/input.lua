-- PÉRIPHÉRIQUES D'ENTRÉE

hl.config({
    input = {
        kb_layout  = "fr",
        kb_variant = "oss",
        kb_model   = "",
        kb_options = "",
        kb_rules   = "",

        numlock_by_default = true,
        follow_mouse       = 1,
        sensitivity        = 0,
        -- Fermer une fenêtre rend le focus à celle utilisée juste avant (ordre d'usage), pas à sa voisine (24/12/2026).
        focus_on_close     = 2,

        touchpad = {
            natural_scroll          = true,
            tap_to_click            = true,
            tap_and_drag            = true,
            scroll_factor           = 1.5,
            middle_button_emulation = true,
            clickfinger_behavior    = false,
            disable_while_typing    = true,
            drag_lock               = false,
        },
    },
})

-- Pavé tactile coupé par Super+F6 / la touche pavé tactile (toggle-touchpad.sh) : un rechargement de la config le rallumerait,
-- on relit donc l'état de la session (XDG_RUNTIME_DIR, vidé au démarrage) et on le recoupe.
do
    local f = io.open((os.getenv("XDG_RUNTIME_DIR") or "/tmp") .. "/touchpad-state", "r")
    if f then
        local etat = (f:read("l") or ""):match("^%s*(%d)")
        f:close()
        if etat == "0" then hl.device({ name = "asup1204:00-093a:2005-touchpad", enabled = false }) end
    end
end

-- ────────────────────────────────────────────────────────────────
-- GESTES TACTILES
-- ────────────────────────────────────────────────────────────────

-- 3 doigts horizontal : change de workspace (suit le doigt, annulable).
hl.gesture({ fingers = 3, direction = "horizontal", action = "workspace" })

-- 3 doigts en pincement : zoom de l'écran autour du curseur (écarter agrandit, resserrer revient). Trois doigts pour
-- laisser le pincement à deux doigts aux applis (navigateur, images).
hl.gesture({ fingers = 3, direction = "pinch", action = "cursor_zoom", zoom_level = 1, mode = "live" })

-- 3 doigts vers le haut : la vue d'ensemble de l'île sort en suivant les doigts ; vers le bas : elle se referme.
-- Hyprland envoie seulement la montée parcourue (événement « custom »), sans lancer de programme ; l'île fait le reste
-- (verre liquide uniquement, voir overviewGesture dans shell.qml).
local vue = { monte = 0, envoye = 0 }
local function ileVue(msg) hl.dispatch(hl.dsp.event("ile-vue " .. msg)) end
hl.gesture({ fingers = 3, direction = "vertical", action = {
    start = function(e)
        vue.monte, vue.envoye = -e.delta.y, 0
        ileVue("debut")
    end,
    update = function(e)
        vue.monte = vue.monte - e.delta.y
        if math.abs(vue.monte - vue.envoye) >= 3 then
            vue.envoye = vue.monte
            ileVue(string.format("suite %.0f", vue.monte))
        end
    end,
    finish = function(e) ileVue(string.format("fin %.0f %d", vue.monte, e.cancelled and 1 or 0)) end,
} })

-- 4 doigts (22/12/2026) : haut = plein écran, bas = flottante ↔ tuilée, gauche / droite = la fenêtre part au bureau voisin
-- et on la suit (même sens que le changement de bureau à 3 doigts).
hl.gesture({ fingers = 4, direction = "up",   action = "fullscreen" })
hl.gesture({ fingers = 4, direction = "down", action = "float" })
hl.gesture({ fingers = 4, direction = "left",  action = function() hl.dispatch(hl.dsp.window.move({ workspace = "r+1" })) end })
hl.gesture({ fingers = 4, direction = "right", action = function() hl.dispatch(hl.dsp.window.move({ workspace = "r-1" })) end })

-- Avec Super maintenu (24/12/2026 ; Hyprland compare les modificateurs exactement : les gestes ci-dessus ne bougent pas) :
-- 3 doigts vers le bas = fermer la fenêtre active (elle suit les doigts, annulable en revenant) ;
-- 3 doigts vers le haut = scratchpad terminal (ouvre ou masque, le lance s'il n'existe pas encore).
hl.gesture({ fingers = 3, direction = "down", mods = "SUPER", action = "close" })
hl.gesture({ fingers = 3, direction = "up",   mods = "SUPER", action = function()
    hl.exec_cmd("~/.config/Scripts/hypr/scratchpad-comms.sh toggle terminal")
end })

hl.config({
    gestures = {
        -- Distance en px pour valider un swipe complet. 1.5x le défaut :
        -- évite les changements de workspace involontaires en tapant.
        workspace_swipe_distance   = 450,
        -- Verrouille l'axe : un swipe horizontal ne dérive pas en vertical.
        workspace_swipe_direction_lock = true,
        -- Ne crée pas de workspace au-delà du dernier — la config assigne
        -- 1-5 à eDP-1 et 6-10 à HDMI-A-1 (cf. workspaces.lua), on ne veut
        -- pas d'un workspace 11 orphelin au premier swipe trop appuyé.
        workspace_swipe_create_new = false,
        -- Ne boucle pas du workspace 5 au 1.
        workspace_swipe_forever    = false,
    },
})
