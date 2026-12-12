-- titre-propre.lua
-- Fournit à la barre du haut d'uosc (script-opts/uosc.conf) :
--   user-data/titre : nom lisible tiré du fichier
--     « South Park S05E08 MULTi 1080p BluRay x264-GLaDOS.mkv » → « South Park · S05E08 »
--     « Lesbian Step-Daughters 8 - Scene 2 - … » → « Lesbian Step-Daughters 8 · Scène 2 · … »
--     nom aléatoire (« 0gxs7wixii…_source.mp4 ») → titre des métadonnées, sinon dossier
--   user-data/fin : « fin à 23:42 » (tient compte de la vitesse), vide en pause
-- media-title n'est pas modifié : watch-later et l'île (MPRIS) restent inchangés.

local utils = require "mp.utils"

-- Étiquettes de release à retirer (comparées en minuscules, mot entier)
local tags = {}
for t in ([[multi vff vfq vf vfi vo vostfr truefrench french subfrench
    2160p 1080p 1080i 720p 576p 480p 4k uhd hd fhd sd hdr hdr10 dv dolby vision sdr
    bluray blu-ray bdrip brrip remux web web-dl webdl webrip hdtv dvdrip dvd hdlight
    x264 x265 h264 h265 h.264 h.265 hevc avc av1 xvid divx 10bit 8bit
    aac aac2.0 ac3 eac3 dts dts-hd truehd atmos ddp ddp5.1 dd5.1 5.1 7.1 2.0 mp3 opus
    proper repack internal custom complete integrale]]):gmatch("%S+") do
    tags[t] = true
end

local function trim(s) return (s:gsub("^[%s%-·_.]+", ""):gsub("[%s%-·_.]+$", "")) end

local function looks_random(s)
    -- un seul « mot » (sans espace ni . - séparateur), long, chiffres et
    -- lettres mêlés : identifiant de site (« 0gxs7wixii0b0ht4nqqhd_source »)
    s = s:gsub("_source$", "")
    return not s:find("[%s%.%-_]") and #s >= 12 and s:find("%d") ~= nil and s:find("%a") ~= nil
end

local function clean(name)
    local s = name:gsub("%.[%w]+$", "")              -- extension
    s = s:gsub("^www%.[^%s]+%s*%-%s*", "")             -- « www.site.tld - »
    s = s:gsub("%b[]", " "):gsub("%b{}", " ")          -- [groupe] {…}
    if not s:find(" ") then s = s:gsub("[._]", " ") end -- Nom.Avec.Points
    s = s:gsub("_", " ")
    -- -GROUPE collé à la dernière étiquette (x264-GLaDOS)
    s = s:gsub("(%S+)%-(%w+)$", function(a, g)
        if tags[a:lower()] then return a end
    end)
    -- Coupe au premier tag technique : tout ce qui suit est du bruit
    local out = {}
    for w in s:gmatch("%S+") do
        local lw = w:lower():gsub("[%(%)]", "")
        if tags[lw] then break end
        out[#out + 1] = w
    end
    s = table.concat(out, " ")
    s = s:gsub("%s+[Ss](%d%d?)[Ee](%d%d?)", function(a, b)
        return string.format(" · S%02dE%02d", tonumber(a), tonumber(b))
    end)
    s = s:gsub("%s%(?([12][90]%d%d)%)?$", " (%1)")       -- année finale
    s = s:gsub("[Ss]cene%s*(%d+)", "Scène %1")
    s = s:gsub("%s+%-%s+", " · ")
    s = s:gsub("%s+", " ")
    s = s:gsub("·%s*·", "·")
    return trim(s)
end

local function update_title()
    local path = mp.get_property("path", "")
    if path == "" then return end
    local dir, file = utils.split_path(path)
    local base = file:gsub("%.[%w]+$", "")
    local t = clean(file)
    if t == "" or looks_random(base) then
        local meta = mp.get_property("metadata/by-key/title", "")
        if meta ~= "" and not looks_random(meta) then
            t = clean(meta .. ".x")
        else
            local parent = dir:gsub("/$", ""):match("([^/]+)$") or ""
            t = clean(parent .. ".x")
            if t == "" then t = base end
        end
    end
    mp.set_property("user-data/titre", t)
end

local function update_fin()
    local rem = mp.get_property_number("playtime-remaining")
    if not rem or mp.get_property_bool("pause") or mp.get_property_bool("idle-active") then
        mp.set_property("user-data/fin", "")
        return
    end
    mp.set_property("user-data/fin", "fin à " .. os.date("%H:%M", os.time() + math.floor(rem + 0.5)))
end

mp.register_event("file-loaded", function() update_title(); update_fin() end)
mp.observe_property("pause", "bool", update_fin)
mp.observe_property("speed", "number", update_fin)
mp.register_event("seek", update_fin)
mp.register_event("playback-restart", update_fin)
mp.add_periodic_timer(20, update_fin)
