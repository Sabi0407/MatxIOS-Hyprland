-- fond-style.lua — fond de la fenêtre mpv selon le style de l'île (Material / Glass), appliqué À CHAUD.
-- Hors plein écran : translucide en Glass (fondu avec le flou d'Hyprland), opaque en Material.
-- Plein écran : noir plein. Fonds d'écran vidéo (~/Images) : on ne touche à rien.
-- Le style est relu dans flags.json toutes les 1,5 s : une bascule Material ↔ Glass agit sans relancer mpv
-- (un profil mpv, lui, est figé au démarrage, d'où ce script plutôt qu'un background-color dans mpv.conf).
local home = os.getenv("HOME") or ""
local flags = (os.getenv("XDG_STATE_HOME") or (home .. "/.local/state")) .. "/dynamique-island/flags.json"
local last = nil

local function style()
    local f = io.open(flags, "r")
    if not f then return "material" end
    local t = f:read("a") or ""
    f:close()
    return t:match('"uiStyle"%s*:%s*"(%a+)"') or "material"
end

local function apply()
    local path = mp.get_property("path") or ""
    if path:find("/Images/", 1, true) then return end
    local color
    if mp.get_property_bool("fullscreen") then
        color = "#FF000000"
    elseif style() == "material" then
        color = "#FF0b0408"
    else
        color = "#B80b0408"
    end
    if color ~= last then
        last = color
        mp.set_property("background-color", color)
    end
end

mp.observe_property("fullscreen", "bool", apply)
mp.register_event("file-loaded", apply)
mp.add_periodic_timer(1.5, apply)
apply()
