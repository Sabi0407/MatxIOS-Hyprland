-- echap-prudent.lua — filet de sécurité : Échap ne sort du plein écran que si la fenêtre a le focus depuis plus de 0,4 s.
-- Évite qu'un Échap destiné à autre chose (fermeture d'un scratchpad, par exemple) qui arrive au moment où mpv
-- reprend le focus fasse retrécir le film. Échap reste libre pour uosc (menus) : seul le plein écran est protégé.
local mp = require "mp"
local GRACE = 0.4
local focus_since = mp.get_time() - 10

mp.observe_property("focused", "native", function(_, v)
    if v then focus_since = mp.get_time() end
end)

mp.add_key_binding(nil, "echap", function()
    if mp.get_time() - focus_since < GRACE then return end
    if mp.get_property_bool("fullscreen") then mp.set_property_bool("fullscreen", false) end
end)
