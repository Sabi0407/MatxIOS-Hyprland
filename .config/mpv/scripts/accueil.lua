-- accueil.lua — écran d'accueil quand mpv est ouvert SANS fichier : « REPRENDRE » et jusqu'à 4 fichiers commencés (les plus
-- récents d'abord) avec l'endroit où tu t'étais arrêté ; 1 à 4 les rouvre (la position est restaurée par mpv).
-- Source : le dossier watch_later de mpv. Depuis `write-filename-in-watch-later-config=yes` (mpv.conf) chaque entrée garde le
-- chemin de son fichier : les entrées plus anciennes, sans chemin, ne sont pas listées. Fichiers disparus et débuts de
-- lecture (< 30 s) ignorés. L'indicateur d'inactivité d'uosc est coupé pendant l'affichage.
package.path = mp.command_native({"expand-path", "~~/script-modules/?.lua;"}) .. package.path
local mp = require "mp"
local utils = require "mp.utils"
local ile = require "ile"

local MAX, MIN_START = 4, 30
local ov = mp.create_osd_overlay("ass-events")
ov.z = 900
local items, bound = {}, false

local function esc(s) return (s:gsub("\\", "\\\\"):gsub("{", "\\{"):gsub("}", "\\}"):gsub("\n", " ")) end
local function clock(sec)
    sec = math.max(0, math.floor(sec + 0.5))
    local h, m, s = math.floor(sec / 3600), math.floor((sec % 3600) / 60), sec % 60
    if h > 0 then return string.format("%d:%02d:%02d", h, m, s) end
    return string.format("%d:%02d", m, s)
end

-- « South.Park.S05E08.MULTi.1080p.BluRay.x264-GLaDOS.mkv » → « South Park · S05E08 »
local MARKS = { " %d%d%d%d?p", " MULTi", " VOSTFR", " VFF", " VFQ", " TRUEFRENCH", " WEB", " BluRay", " BDRip", " x26[45]",
                " HDR", " AV1", " REMUX", " HEVC", " DVDRip", " HDTV" }
local function nice(path)
    local name = (path:match("([^/]+)$") or path):gsub("%.%w+$", ""):gsub("[._]+", " ")
    local cut = #name + 1
    for _, pat in ipairs(MARKS) do
        local i = name:find(pat)
        if i and i < cut then cut = i end
    end
    name = name:sub(1, cut - 1):gsub("%s+$", "")
    local series, ep = name:match("^(.-)%s+([Ss]%d+[Ee]%d+)$")
    if series and series ~= "" then name = series .. " · " .. ep:upper() end
    return name ~= "" and name or path
end

-- Lecture ASYNCHRONE et bornée : le dossier watch_later peut contenir des milliers d'entrées (1500+) ; les ouvrir toutes
-- bloquait mpv à l'ouverture de la fenêtre (affichage haché). `ls -t` donne les plus récentes d'abord, on n'en lit que 80.
local function parse_entries(names, dir)
    local out, seen = {}, {}
    for _, f in ipairs(names) do
        local full = utils.join_path(dir, f)
        local fh = io.open(full, "r")
        if fh then
            local first = fh:read("*l") or ""
            local body = fh:read("*a") or ""
            fh:close()
            local path = first:match("^#%s*(.+)$")
            local start = tonumber((first .. "\n" .. body):match("start=([%d%.]+)"))
            if path and start and start >= MIN_START and not seen[path] then
                local info = utils.file_info(path)
                if info and info.is_file then
                    seen[path] = true
                    out[#out + 1] = { path = path, start = start }
                    if #out >= MAX then break end
                end
            end
        end
    end
    return out
end

local function read_entries(cb)
    local dir = mp.get_property("watch-later-directory", "")
    if dir == "" then dir = "~~state/watch_later/" end
    dir = mp.command_native({ "expand-path", dir })
    mp.command_native_async({
        name = "subprocess", playback_only = false, capture_stdout = true,
        args = { "sh", "-c", 'cd "$1" 2>/dev/null && ls -t | head -n 80', "sh", dir },
    }, function(ok, res)
        local names = {}
        if ok and res and res.status == 0 then
            for line in (res.stdout or ""):gmatch("[^\n]+") do names[#names + 1] = line end
        end
        cb(parse_entries(names, dir))
    end)
end

local function draw()
    local W, H = mp.get_osd_size()
    if not W or W <= 0 or #items == 0 then ov:remove(); return end
    local k = H / 1080
    local acc = ile.ass(ile.palette().primary, "FFCA9C")
    local x, y = math.floor(W * 0.12), math.floor(H * 0.30)
    local fsL, fsR, fsF = math.floor(20 * k + 0.5), math.floor(36 * k + 0.5), math.floor(22 * k + 0.5)
    local row = math.floor(70 * k + 0.5)
    local ev = {}
    ev[#ev + 1] = string.format("{\\an7\\pos(%d,%d)\\fnAdwaita Sans\\b1\\fs%d\\fsp%d\\bord0\\shad0\\1c&H%s&}REPRENDRE", x, y, fsL, math.floor(5 * k), acc)
    for i, e in ipairs(items) do
        local ry = y + math.floor(fsL * 2.2) + (i - 1) * row
        ev[#ev + 1] = string.format("{\\an7\\pos(%d,%d)\\fnAdwaita Sans\\b1\\fs%d\\bord0\\shad0\\1c&H%s&}%d", x, ry, fsR, acc, i)
        ev[#ev + 1] = string.format("{\\an7\\pos(%d,%d)\\fnAdwaita Sans\\b1\\fs%d\\bord0\\shad2\\1c&HFFFFFF&\\4c&H000000&\\4a&H90&}%s",
            x + math.floor(56 * k), ry, fsR, esc(nice(e.path)))
        ev[#ev + 1] = string.format("{\\an7\\pos(%d,%d)\\fnAdwaita Sans\\b0\\fs%d\\bord0\\shad1\\1c&HBFBFBF&\\4c&H000000&\\4a&H90&}à %s",
            x + math.floor(56 * k), ry + math.floor(fsR * 1.15), fsF, clock(e.start))
    end
    ev[#ev + 1] = string.format("{\\an1\\pos(%d,%d)\\fnAdwaita Sans\\b0\\fs%d\\bord0\\shad0\\1c&H9A9A9A&}Glisse un fichier ici, ou Maj + clic droit pour le menu",
        x, math.floor(H * 0.90), fsF)
    ov.res_x, ov.res_y = W, H
    ov.data = table.concat(ev, "\n")
    ov:update()
end

local function unbind()
    if not bound then return end
    for i = 1, MAX do mp.remove_key_binding("accueil-" .. i) end
    bound = false
end

local function open(i)
    local e = items[i]
    if e then mp.commandv("loadfile", e.path) end
end

local gen = 0
local function enter()
    gen = gen + 1
    local mine = gen
    read_entries(function(list)
        if mine ~= gen or not mp.get_property_bool("idle-active") then return end
        items = list
        mp.commandv("script-message-to", "uosc", "disable-elements", mp.get_script_name(), #items > 0 and "idle_indicator" or "")
        if #items == 0 then ov:remove(); return end
        for i = 1, math.min(MAX, #items) do
            mp.add_forced_key_binding(tostring(i), "accueil-" .. i, function() open(i) end)
        end
        bound = true
        draw()
    end)
end

local function leave()
    gen = gen + 1
    unbind()
    items = {}
    ov:remove()
    mp.commandv("script-message-to", "uosc", "disable-elements", mp.get_script_name(), "")
end

mp.observe_property("idle-active", "bool", function(_, idle)
    if idle then enter() else leave() end
end)
-- Pendant que la fenêtre s'agrandit (animation du gestionnaire de fenêtres), l'ancien dessin reste affiché : libass le met à
-- l'échelle tout seul, sans à-coups. Le texte n'est redessiné net qu'une fois la taille stabilisée.
local settle = mp.add_timeout(0.18, function() if #items > 0 then draw() end end)
settle:kill()
mp.observe_property("osd-dimensions", "native", function() if #items > 0 then settle:kill(); settle:resume() end end)
mp.register_event("shutdown", function() ov:remove() end)
