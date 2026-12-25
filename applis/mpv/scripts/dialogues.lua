-- dialogues.lua — « Égaliser les dialogues » (Alt+D, ou clic droit → Audio)
-- Filtre dynaudnorm : remonte les passages calmes (voix) et contient les pics
-- (explosions, musique) ; pour les films où on monte le son pour entendre
-- les dialogues puis on sursaute. Valable pour la session mpv en cours.

package.path = mp.command_native({"expand-path", "~~/script-modules/?.lua;"}) .. package.path
local ile = require "ile"

local LABEL = "@dialogues"
local FILTER = LABEL .. ":lavfi=[dynaudnorm=f=150:g=15:p=0.9:m=10:s=12]"

local function active()
    for _, f in ipairs(mp.get_property_native("af") or {}) do
        if f.label == "dialogues" then return true end
    end
    return false
end

local function toggle()
    mp.commandv("af", "toggle", FILTER)
    ile.say(active() and "Dialogues égalisés : activé" or "Dialogues égalisés : désactivé", "speaker")
end

mp.add_key_binding(nil, "dialogues-toggle", toggle)
