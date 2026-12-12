-- cinema.lua — « mode cinéma » : en plein écran sur une VIDÉO, Hyprland coupe le flou, la lueur et les animations
-- (Scripts/hypr/cinema-mode.sh) ; tout est rétabli en sortant du plein écran, en changeant pour un fichier audio ou une
-- image, ou en quittant mpv. Rien à régler : coupure avec ~/.local/state/cinema-mode.disabled.
local mp = require "mp"

local SCRIPT = (os.getenv("HOME") or "") .. "/.config/Scripts/hypr/cinema-mode.sh"
local active = false

-- Vidéo « vraie » : ni pochette d'album, ni image fixe (fonds d'écran).
local function is_video()
    local t = mp.get_property_native("current-tracks/video")
    return t ~= nil and not t.albumart and not t.image
end

local function set(on)
    if on == active then return end
    active = on
    mp.commandv("run", SCRIPT, on and "on" or "off", tostring(mp.get_property_number("pid", 0)))
end

local function refresh()
    set(mp.get_property_native("fullscreen") == true and is_video())
end

mp.observe_property("fullscreen", "bool", refresh)
mp.observe_property("current-tracks/video", "native", refresh)
mp.register_event("shutdown", function() set(false) end)
