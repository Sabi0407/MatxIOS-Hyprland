-- carte-titre.lua — carte de titre au début d'une vidéo : « South Park » en grand, « S05E08 · 22 min · fin à 23:42 » dessous,
-- avec une barre à la couleur d'accent de l'île ; fondu à l'entrée (0,45 s), maintien (3,4 s), fondu à la sortie (0,7 s).
-- Le titre vient de titre-propre.lua (user-data/titre) ; sans lui, media-title. Pas de carte quand on reprend en cours de
-- fichier (reprise.lua affiche déjà sa carte) ni pour les images et les fichiers audio.
package.path = mp.command_native({"expand-path", "~~/script-modules/?.lua;"}) .. package.path
local mp = require "mp"
local ile = require "ile"

local HOLD, FADE_IN, FADE_OUT = 3.4, 0.45, 0.7
local ov = mp.create_osd_overlay("ass-events")
ov.z = 900
local tick, t0

local function alpha(f) return string.format("&H%02X&", math.floor((1 - math.max(0, math.min(1, f))) * 255 + 0.5)) end
local function esc(s) return (s:gsub("\\", "\\\\"):gsub("{", "\\{"):gsub("}", "\\}"):gsub("\n", " ")) end
local function is_video()
    local t = mp.get_property_native("current-tracks/video")
    return t ~= nil and not t.albumart and not t.image
end
local function fmt_dur(sec)
    local m = math.floor(sec / 60 + 0.5)
    if m >= 60 then return string.format("%d h %02d", math.floor(m / 60), m % 60) end
    return m .. " min"
end

local function lines()
    local titre = mp.get_property_native("user-data/titre") or ""
    if titre == "" then titre = mp.get_property("media-title") or "" end
    local main, rest = titre:match("^(.-) · (.+)$")
    if not main then main = titre end
    local info = {}
    if rest and rest ~= "" then info[#info + 1] = rest end
    local dur = mp.get_property_number("duration", 0)
    if dur and dur > 0 then
        local left = dur - (mp.get_property_number("time-pos", 0) or 0)
        info[#info + 1] = fmt_dur(dur)
        info[#info + 1] = "fin à " .. os.date("%H:%M", os.time() + math.max(0, left) / math.max(0.1, mp.get_property_number("speed", 1)))
    end
    return main, table.concat(info, " · ")
end

local function draw(f)
    local W, H = mp.get_osd_size()
    if not W or W <= 0 then return end
    local main, info = lines()
    if main == "" then ov:remove(); return end
    f = f * f * (3 - 2 * f)                                   -- fondu adouci
    local k = H / 1080
    local x, y = math.floor(W * 0.06), math.floor(H * 0.74)
    local fs1, fs2 = math.floor(54 * k + 0.5), math.floor(26 * k + 0.5)
    local bw, gap = math.max(3, math.floor(6 * k + 0.5)), math.floor(20 * k + 0.5)
    local bar_h = math.floor(fs1 * 1.25 + (info ~= "" and fs2 * 1.5 or 0) + 0.5)
    local acc = ile.ass(ile.palette().primary, "FFCA9C")
    local ev = {}
    ev[#ev + 1] = string.format("{\\an7\\pos(%d,%d)\\bord0\\shad0\\1c&H%s&\\1a%s\\p1}m 0 0 l %d 0 l %d %d l 0 %d{\\p0}",
        x, y, acc, alpha(f), bw, bw, bar_h, bar_h)
    ev[#ev + 1] = string.format("{\\an7\\pos(%d,%d)\\fnAdwaita Sans\\b1\\fs%d\\bord0\\shad2\\1c&HFFFFFF&\\1a%s\\4c&H000000&\\4a%s}%s",
        x + bw + gap, y - math.floor(5 * k), fs1, alpha(f), alpha(f * 0.55), esc(main))
    if info ~= "" then
        ev[#ev + 1] = string.format("{\\an7\\pos(%d,%d)\\fnAdwaita Sans\\b0\\fs%d\\bord0\\shad1\\1c&HE8E8E8&\\1a%s\\4c&H000000&\\4a%s}%s",
            x + bw + gap, y + math.floor(fs1 * 1.2), fs2, alpha(f * 0.9), alpha(f * 0.5), esc(info))
    end
    ov.res_x, ov.res_y = W, H
    ov.data = table.concat(ev, "\n")
    ov:update()
end

local function stop()
    if tick then tick:kill(); tick = nil end
    ov:remove()
end

local function run()
    stop()
    t0 = mp.get_time()
    tick = mp.add_periodic_timer(1 / 30, function()
        local e = mp.get_time() - t0
        if e < FADE_IN then draw(e / FADE_IN)
        elseif e < FADE_IN + HOLD then draw(1)
        elseif e < FADE_IN + HOLD + FADE_OUT then draw(1 - (e - FADE_IN - HOLD) / FADE_OUT)
        else stop() end
    end)
end

mp.register_event("file-loaded", function()
    stop()
    mp.add_timeout(0.35, function()
        if is_video() and (mp.get_property_number("time-pos", 0) or 0) < 30 then run() end
    end)
end)
mp.register_event("end-file", stop)
mp.register_event("shutdown", stop)
