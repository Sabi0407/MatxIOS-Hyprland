-- CONFIGURATION HYPRLAND (VERSION LUA)

-- Variables d'environnement (retourne aussi les vars pour les autres modules)
require("configs.env")

-- Index des raccourcis pour la carte de l'île (24/12/2026) : note chaque hl.bind jusqu'à index.fin(), tout en bas.
local index = require("configs.index-raccourcis")

-- Moniteurs — disposition physique : laptop à GAUCHE, MSI à sa DROITE.
-- Ces valeurs doivent rester alignées avec :
--   - configs/monitors.lua                (mode_etendu)
--   - Scripts/hypr/gestion-capot-ecrans.sh (POSITION_PORTABLE_OUVERT / _EXTERNE_OUVERT_Y)
-- supports_hdr = -1 : pas de métadonnées HDR (inutilisables, gestion des couleurs coupée dans look.lua). Sinon Hyprland en envoie
-- au premier affichage et le noyau fait un changement de mode complet (dalle OLED coupée ~1,9 s). hl.monitor repart de la
-- règle existante de la sortie : cette clé reste valable pour les règles suivantes (monitors.lua, capot, île).
hl.monitor({ output = "eDP-1",    mode = "preferred", position = "0x140",    scale = 1, supports_hdr = -1 })
hl.monitor({ output = "HDMI-A-1", mode = "highres", position = "1920x140", scale = 1, supports_hdr = -1 })
require("configs.monitors")
-- Règles d'écrans appliquées pendant la session (écrites par capot-wallpaper-common.sh, règles complètes mirror/disabled
-- comprises) : un rechargement garde donc la disposition. Fichier de session (XDG_RUNTIME_DIR, tmpfs), jamais relu au
-- démarrage suivant ; pcall : un fichier abîmé ne doit pas empêcher la configuration de se charger.
do
    local runtimeMonitorsFile = (os.getenv("XDG_RUNTIME_DIR") or "/tmp") .. "/hypr-monitors-state.lua"
    local chunk = loadfile(runtimeMonitorsFile)
    if chunk then
        pcall(chunk)
    end
end

-- Mode « externe seul » actif (marqueur posé par gestion-capot-ecrans.sh dans XDG_RUNTIME_DIR, donc propre à la session) :
-- un rechargement (hyprctl reload, changement de fond d'écran…) garde l'écran du portable éteint et l'externe en 0x0.
-- Sans lui, l'état des écrans de la session rallumait eDP-1 à côté de l'externe resté en 0x0 : « le moniteur HDMI-A-1 chevauche un ou
-- plusieurs autres ». Sans écran externe branché, rien n'est éteint (jamais d'écran noir).
do
    local marqueur = (os.getenv("XDG_RUNTIME_DIR") or "/tmp") .. "/hypr-externe-seul"
    local f = io.open(marqueur, "r")
    if f then
        f:close()
        if hl.get_monitor("HDMI-A-1") ~= nil then
            hl.monitor({ output = "eDP-1",    disabled = true })
            hl.monitor({ output = "HDMI-A-1", mode = "highres", position = "0x0", scale = 1 })
        end
    end
end

-- Périphériques d'entrée
require("configs.input")

-- Apparence, animations, layout
require("configs.look")

-- Règles fenêtres et layers
require("configs.windowrules")

-- Dispositions maison en Lua (grille) : avant workspaces.lua, qui rejoue la disposition mémorisée de chaque bureau
require("configs.dispositions")

-- Workspaces → moniteurs
require("configs.workspaces")

-- Bureaux, disposition, terminal avalé (généré par la fenêtre Réglages)
require("configs.comportement")

-- Raccourcis clavier
require("configs.keybindings")
require("configs.island-bounds")
require("configs.scratch-follow")
require("configs.perf-flou")
require("configs.urgence")
require("configs.ombre-adaptative")
require("configs.positions-flottantes")
require("configs.super-raccourcis")
require("configs.scratch-autohide")
require("configs.reduction")

-- Permissions (capture d'écran, claviers, plugins) : avant autostart.lua, voir le fichier
require("configs.permissions")

-- Applications au démarrage
require("configs.autostart")

-- Réveil de l'écran après extinction DPMS (cf. listener 360s de hypridle.conf).
-- Filet de sécurité : si hypridle rate son on-resume, une touche ou un
-- mouvement souris rallume quand même l'écran.
hl.config({
    misc = {
        key_press_enables_dpms  = true,
        mouse_move_enables_dpms = true,
        -- Filet de sécurité du verrou : si l'écran de verrouillage Quickshell plante (écran rouge), on peut en relancer un
        -- depuis un TTY (`hyprctl --instance 0 dispatch 'hl.dsp.exec_cmd("qs -c lock")'`) au lieu de devoir quitter Hyprland.
        -- En config Lua, « dispatch » attend une expression Lua : l'ancienne forme `dispatch exec "…"` renvoie une erreur.
        allow_session_lock_restore = true,
        -- Au démarrage, avant que l'île n'affiche le fond d'écran choisi, Hyprland montrait son fond par défaut (logo / illustration) :
        -- plus de fond par défaut ni de logo, un fond uni sombre le temps que l'île arrive.
        force_default_wallpaper = 0,
        disable_hyprland_logo   = true,
        disable_splash_rendering = true,
        background_color        = 0xff0a0a0a,
    },
})

-- Pas de bandeaux de nouveautés / dons de Hyprland.
hl.config({
    ecosystem = { no_update_news = true, no_donation_nag = true },
})

-- Fin de l'index des raccourcis (configs/index-raccourcis.lua) : fonctions d'origine remises, index écrit.
index.fin()
