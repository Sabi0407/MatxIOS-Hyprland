-- nuit.lua — « Mode nuit » (Alt+N, ou clic droit → Audio) : compresse la dynamique du son.
-- Les passages faibles (voix, murmures) sont remontés, les pics (explosions, musique) sont écrasés puis limités à environ
-- -3 dB : on entend tout sans monter le volume ni réveiller le voisinage. Mesuré sur un signal de test (crêtes) :
-- murmure +8 dB, dialogue +5,7 dB, explosion -6,9 dB ; l'écart explosion / dialogue passe de 19 à 6,4 dB. Indépendant de « Égaliser les dialogues »
-- (Alt+D) : les deux se combinent (étiquettes différentes). Valable pour la session mpv en cours.
--   acompressor : seuil ≈ -26 dB, rapport 3:1, attaque 15 ms, relâche 300 ms, gain de compensation ≈ +8 dB
--   alimiter    : plafond à 0,7 (≈ -3 dB), sans normalisation automatique
local mp = require "mp"
package.path = mp.command_native({"expand-path", "~~/script-modules/?.lua;"}) .. package.path
local ile = require "ile"

local LABEL = "@nuit"
local FILTER = LABEL .. ":lavfi=[acompressor=threshold=0.05:ratio=3:attack=15:release=300:makeup=2.5,alimiter=limit=0.7:level=0]"

local function active()
    for _, f in ipairs(mp.get_property_native("af") or {}) do
        if f.label == "nuit" then return true end
    end
    return false
end

local function toggle()
    mp.commandv("af", "toggle", FILTER)
    ile.say(active() and "Mode nuit : activé (son compressé)" or "Mode nuit : désactivé", "moon")
end

mp.add_key_binding(nil, "nuit-toggle", toggle)
