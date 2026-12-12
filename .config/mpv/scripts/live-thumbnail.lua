-- live-thumbnail.lua
-- Ecrit une capture de la video en cours dans un fichier fixe, lu par l'ile
-- Quickshell (Singletons/Players.qml) comme pochette pour les fichiers locaux
-- sans metadonnee d'art : mpv-mpris n'en fournit jamais (confirme via un dump
-- du dbus Metadata), donc l'ile n'avait que l'icone generique de l'appli en
-- repli. Avec ce script elle affiche une vraie image de la video en cours.
--
-- Une seule capture par fichier, 5 s apres le debut (pas l'ecran noir du
-- tout debut) : le fond de la pilule media reste fixe ensuite. Si la video
-- est en pause a ce moment-la, la capture est prise 1 s apres la reprise.

local thumb_dir = os.getenv("HOME") .. "/.cache/dynamique-island"
local thumb_path = thumb_dir .. "/mpv-live-thumb.jpg"

os.execute("mkdir -p '" .. thumb_dir .. "'")

local done = true

local function take_shot()
    if done then return end
    if mp.get_property_bool("pause") then return end
    if mp.get_property_number("duration", 0) <= 0 then return end
    mp.commandv("screenshot-to-file", thumb_path, "video")
    done = true
end

mp.register_event("file-loaded", function()
    done = false
    mp.add_timeout(5, take_shot)
end)

mp.observe_property("pause", "bool", function(_, paused)
    if not paused and not done then
        mp.add_timeout(1, take_shot)
    end
end)

mp.register_event("shutdown", function()
    os.remove(thumb_path)
end)
