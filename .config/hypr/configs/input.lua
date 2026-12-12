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

-- ────────────────────────────────────────────────────────────────
-- GESTES TACTILES
-- ────────────────────────────────────────────────────────────────

-- 3 doigts horizontal : change de workspace (suit le doigt, annulable).
hl.gesture({ fingers = 3, direction = "horizontal", action = "workspace" })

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
