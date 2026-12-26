-- HYPRLAND DE L'ÉCRAN DE CONNEXION (greetd) — instance minimale lancée sous l'utilisateur « greeter » : elle n'affiche que
-- l'écran Quickshell de ce dossier, puis se ferme quand il a fini (greetd démarre alors la session choisie).
-- Vérifier : Hyprland --verify-config -c <ce fichier>. Les données (fond, photo, couleurs, polices) viennent de CONNEXION_DONNEES.

local ici = debug.getinfo(1, "S").source:match("^@(.*)/[^/]*$") or "."
hl.env("CONNEXION_DONNEES", os.getenv("CONNEXION_DONNEES") or "/var/lib/connexion")
-- États de Quickshell dans le dossier d'exécution (tmpfs) : le dossier personnel de « greeter » (/) n'est pas inscriptible, et
-- rien ne doit survivre d'une connexion à l'autre. Le cache, lui, est permanent si lancer.sh l'a posé (/var/cache/connexion :
-- shaders de Mesa et QML compilé gardés d'un démarrage à l'autre), sinon dans le dossier d'exécution.
local run = os.getenv("XDG_RUNTIME_DIR")
if run and run ~= "" then
    local cache = os.getenv("XDG_CACHE_HOME")
    hl.env("XDG_CACHE_HOME", (cache and cache ~= "") and cache or (run .. "/cache"))
    hl.env("XDG_STATE_HOME", run .. "/state")
    hl.env("XDG_DATA_HOME", run .. "/data")
end
hl.env("XCURSOR_SIZE", "24")
hl.env("HYPRCURSOR_SIZE", "24")
hl.env("QT_QPA_PLATFORM", "wayland")

hl.config({
    input = {
        kb_layout = "fr", kb_variant = "oss",
        numlock_by_default = true,
        follow_mouse = 1,
        touchpad = { natural_scroll = true, tap_to_click = true },
    },
    general = { gaps_in = 0, gaps_out = 0, border_size = 0 },
    decoration = { rounding = 0, shadow = { enabled = false }, blur = { enabled = false } },
    animations = { enabled = false },
    -- sync_gsettings_theme : Hyprland recopiait le thème du curseur dans dconf, impossible pour greeter (avertissements en boucle)
    cursor = { inactive_timeout = 4, hide_on_key_press = true, sync_gsettings_theme = false },
    misc = {
        disable_hyprland_logo = true,
        disable_splash_rendering = true,
        force_default_wallpaper = 0,
        background_color = 0xff0a0a0a,
        key_press_enables_dpms = true,
        mouse_move_enables_dpms = true,
    },
    ecosystem = { no_update_news = true, no_donation_nag = true },
    -- Pas d'appli X11 ici : Xwayland ne faisait que ralentir le démarrage et la fermeture
    xwayland = { enabled = false },
    -- Heure exacte sur chaque ligne du journal de Hyprland : lancer.sh le recopie dans journalctl -t connexion-debug
    debug = { disable_time = false },
    -- Gestion des couleurs coupée, comme dans la session (look.lua)
    render = { cm_enabled = false },
})

-- Écrans : mêmes réglages que la session (configs/hyprland.lua), pour qu'elle n'ait rien à changer à l'ouverture. Tout
-- changement de la propriété « max bpc » de l'écran force le noyau à faire un changement de mode complet (dalle OLED coupée
-- et rallumée, ~1,6 s ; journal i915 du 26/12/2026). Elle vaut 12 au démarrage et Hyprland impose toujours 8 ou 10 : un
-- changement de mode ici est inévitable, mais avec 8 comme la session, la session n'en refait pas un (10 → 8) à l'ouverture.
--   - bitdepth = 8 (défaut de Hyprland, comme la session) ;
--   - supports_hdr = -1 : écran annoncé HDR, Hyprland envoyait au premier affichage des métadonnées HDR « SDR », le noyau
--     ajoutait un infoframe et refaisait un changement de mode complet. Même réglage dans la session.
-- output = "" : règle par défaut, pour tout écran ; le reste comme sans règle (mode, position et échelle automatiques).
hl.monitor({ output = "", mode = "preferred", position = "auto", scale = "auto", bitdepth = 8, supports_hdr = -1 })

-- Luminosité de l'écran (touches Fn) : brightnessctl passe par logind, la session active de l'écran y a droit sans root
hl.bind("XF86MonBrightnessUp",   hl.dsp.exec_cmd("brightnessctl -q set 5%+"), { locked = true, repeating = true })
hl.bind("XF86MonBrightnessDown", hl.dsp.exec_cmd("brightnessctl -q set 5%-"), { locked = true, repeating = true })

hl.on("hyprland.start", function()
    -- L'écran Quickshell ; quand il quitte (session lancée, ou plantage : greetd relance alors l'écran), Hyprland se ferme.
    -- ecran.sh note son code de sortie pour lancer.sh et arrête net ce Hyprland après une connexion réussie (voir ce fichier).
    hl.exec_cmd(ici .. "/ecran.sh")
end)
