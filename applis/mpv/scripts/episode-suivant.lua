-- episode-suivant.lua
-- Dans les 10 dernières secondes d'un épisode (vidéo ≥ 5 min) suivi d'un
-- autre fichier dans la playlist (autoload.lua charge le dossier), une carte
-- « Épisode suivant dans 7 s » apparaît en bas à droite :
--   Entrée → lancer tout de suite
--   Échap → annuler : la vidéo s'arrête sur sa dernière image au lieu
--           d'enchaîner (keep-open pour ce fichier seulement)
-- Sans rien faire, mpv enchaîne normalement à la fin.
-- Revenir en arrière (seek) au-delà des 10 s cache la carte.

local MIN_DURATION = 300
local WINDOW = 10

local ov = mp.create_osd_overlay("ass-events")
ov.z = 50
local shown, cancelled = false, false
local next_title = ""

local function esc(s) return (s:gsub("\\", "\\\\"):gsub("{", "\\{"):gsub("}", "\\}")) end

local function clean(name)
    local s = name:gsub("%.[%w]+$", "")
    if not s:find(" ") then s = s:gsub("[._]", " ") end
    s = s:gsub("%s+[Ss](%d%d?)[Ee](%d%d?).*$", function(a, b)
        return string.format(" · S%02dE%02d", tonumber(a), tonumber(b))
    end)
    return s
end

local function eligible()
    if mp.get_property_number("duration", 0) < MIN_DURATION then return false end
    local path = mp.get_property("path", "")
    if path:find("/Images/", 1, true) then return false end
    local pos, count = mp.get_property_number("playlist-pos", -1), mp.get_property_number("playlist-count", 0)
    return pos >= 0 and pos + 1 < count
end

-- Couleurs de l'île (matugen) : ~/.cache/dynamique-island/colors.json
local function palette()
    local p = { bg = "151515", fg = "dee3e6", dim = "a0a5a8", acc = "89d0ee" }
    local f = io.open((os.getenv("HOME") or "") .. "/.cache/dynamique-island/colors.json", "r")
    if f then
        local t = f:read("*a"); f:close()
        local function get(k) return t:match('"' .. k .. '"%s*:%s*"#(%x%x%x%x%x%x)"') end
        p.bg = get("surface_container") or p.bg
        p.fg = get("cream") or p.fg
        p.dim = get("subtle") or p.dim
        p.acc = get("primary") or p.acc
    end
    return p
end
-- RRGGBB → couleur ASS &HBBGGRR&
local function ass(hex) return "&H" .. hex:sub(5, 6) .. hex:sub(3, 4) .. hex:sub(1, 2) .. "&" end

-- Carte arrondie (dessin ASS) + texte, en bas à droite
local function draw(sec)
    local w, h = mp.get_osd_size()
    if not w or w == 0 then return end
    ov.res_x, ov.res_y = w, h
    local c = palette()
    local s = h / 1080
    local cw, ch, m, r = 470 * s, 112 * s, 40 * s, 18 * s
    local x, y = w - cw - m, h - ch - 120 * s
    local box = string.format(
        "{\\an7\\pos(%d,%d)\\bord0\\shad0\\1c" .. ass(c.bg) .. "\\1a&H10&\\p1}m %d 0 l %d 0 b %d 0 %d 0 %d %d l %d %d b %d %d %d %d %d %d l %d %d b %d %d %d %d 0 %d l 0 %d b 0 %d 0 0 %d 0{\\p0}",
        x, y, r, cw - r, cw, 0, cw, r, cw, ch - r, cw, ch, cw, ch, cw - r, ch, r, ch, 0, ch, 0, ch, ch - r, r, r, r)
    local accent = ass(c.acc)
    local t1 = string.format("{\\an7\\pos(%d,%d)\\fnJetBrainsMono Nerd Font Propo\\fs%d\\bord0\\shad0\\1c" .. ass(c.fg) .. "\\b1}Épisode suivant dans {\\1c%s}%d s",
        x + 24 * s, y + 18 * s, 26 * s, accent, sec)
    local t2 = string.format("{\\an7\\pos(%d,%d)\\fnJetBrainsMono Nerd Font Propo\\fs%d\\bord0\\shad0\\1c" .. ass(c.fg) .. "\\b0\\q2}%s",
        x + 24 * s, y + 50 * s, 21 * s, esc(next_title:sub(1, 42)))
    local t3 = string.format("{\\an7\\pos(%d,%d)\\fnJetBrainsMono Nerd Font Propo\\fs%d\\bord0\\shad0\\1c" .. ass(c.dim) .. "}Entrée : lancer  ·  Échap : rester ici",
        x + 24 * s, y + 80 * s, 17 * s)
    -- barre de progression du compte à rebours
    local bw = (cw - 48 * s) * math.max(0, math.min(1, (WINDOW - sec) / WINDOW))
    local bar = string.format("{\\an7\\pos(%d,%d)\\bord0\\shad0\\1c%s\\p1}m 0 0 l %d 0 l %d %d l 0 %d{\\p0}",
        x + 24 * s, y + ch - 10 * s, accent, bw, bw, 3 * s, 3 * s)
    ov.data = box .. "\n" .. t1 .. "\n" .. t2 .. "\n" .. t3 .. "\n" .. bar
    ov:update()
end

local function hide()
    if not shown then return end
    shown = false
    ov:remove()
    mp.remove_key_binding("ep-next-go")
    mp.remove_key_binding("ep-next-cancel")
end

local function go()
    hide()
    mp.commandv("playlist-next", "force")
end

local function cancel()
    cancelled = true
    hide()
    -- Ne pas enchaîner : rester sur la dernière image de CE fichier
    -- (« yes » ne vaut que pour le dernier de la playlist, « always » pour tous)
    mp.set_property("file-local-options/keep-open", "always")
    mp.osd_message("Lecture automatique annulée", 1.5)
end

local function show()
    shown = true
    local pos = mp.get_property_number("playlist-pos", 0)
    next_title = clean(mp.get_property("playlist/" .. (pos + 1) .. "/filename", ""):match("([^/]+)$") or "")
    mp.add_forced_key_binding("ENTER", "ep-next-go", go)
    mp.add_forced_key_binding("ESC", "ep-next-cancel", cancel)
end

mp.observe_property("playtime-remaining", "number", function(_, rem)
    if not rem or cancelled then hide(); return end
    if rem <= WINDOW and rem > 0.3 and not mp.get_property_bool("pause") and eligible() then
        if not shown then show() end
        draw(math.ceil(rem))
    elseif rem > WINDOW + 1 then
        hide()
    end
end)

mp.register_event("file-loaded", function() cancelled = false; hide() end)
mp.register_event("end-file", function() hide() end)
mp.observe_property("osd-dimensions", "native", function() if shown then draw(math.ceil(mp.get_property_number("playtime-remaining", 0))) end end)
