-- GÉNÉRÉ par la fenêtre Réglages (Fenêtres › Bureaux / Disposition / Comportement) via
-- Scripts/quickshell/hypr-layout-set.py. Ne pas éditer à la main : la
-- source est comportement.json, ce fichier est réécrit à chaque changement.

hl.config({
    binds = { workspace_back_and_forth = false },
    general = {
        snap = { enabled = false, window_gap = 10, monitor_gap = 10 },
        extend_border_grab_area = 15,
        gaps_workspaces = 0,
    },
    misc = {
        enable_swallow = true,
        swallow_regex = "^(kitty)$",
        swallow_exception_regex = "^(wev|.*[Nn]vim.*)$",
        focus_on_activate = false,
        on_focus_under_fullscreen = 2,
        animate_manual_resizes = false,
        animate_mouse_windowdragging = false,
    },
    decoration = {
        fullscreen_opacity = 1.00,
    },
    cursor = {
        hide_on_key_press = false,
        inactive_timeout = 0.0,
        no_warps = false,
    },
    group = {
        auto_group = true,
        insert_after_current = true,
        merge_groups_on_drag = true,
        groupbar = { enabled = true, height = 14, font_size = 8, gradients = false },
    },
})

-- Toujours flottantes

-- Appli → bureau
hl.window_rule({ match = { class = "^(discord|vesktop)$" }, workspace = "3 silent" })
