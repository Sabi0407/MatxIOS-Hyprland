-- ecran-pause.lua — écran de pause : après 0,9 s de pause, un voile sombre doux avec « EN PAUSE », le titre propre, la position
-- (« 12:34 sur 42:10 ») et « fin à 23:42 si tu reprends maintenant ». Fondu à l'entrée et à la sortie ; il disparaît à la
-- reprise, à un saut dans la vidéo (déplacement, image par image), quand la fenêtre perd le focus (focus_pause.lua met
-- alors en pause tout seul : pas de voile) ou quand un menu d'uosc est ouvert. Vidéos seulement.
--   script-opts : ecran-pause-delay=0.9 ; ecran-pause-focus_required=no (pour les essais sans fenêtre active)
package.path = mp.command_native({"expand-path", "~~/script-modules/?.lua;"}) .. package.path
local mp = require "mp"
local ile = require "ile"
local options = require "mp.options"

local opts = { delay = 0.9, focus_required = true }
options.read_options(opts, "ecran-pause")

local FADE_IN, FADE_OUT, VEIL = 0.30, 0.20, 0.50
local ov = mp.create_osd_overlay("ass-events")
ov.z = 900
local delay_timer, tick
local level, target = 0, 0          -- opacité courante (0..1) et cible
local last_pos

local function alpha(f) return string.format("&H%02X&", math.floor((1 - math.max(0, math.min(1, f))) * 255 + 0.5)) end
local function esc(s) return (s:gsub("\\", "\\\\"):gsub("{", "\\{"):gsub("}", "\\}"):gsub("\n", " ")) end
local function is_video()
    local t = mp.get_property_native("current-tracks/video")
    return t ~= nil and not t.albumart and not t.image
end
local function clock(sec)
    sec = math.max(0, math.floor(sec + 0.5))
    local h, m, s = math.floor(sec / 3600), math.floor((sec % 3600) / 60), sec % 60
    if h > 0 then return string.format("%d:%02d:%02d", h, m, s) end
    return string.format("%d:%02d", m, s)
end

local function draw()
    local W, H = mp.get_osd_size()
    if not W or W <= 0 or level <= 0.005 then ov:remove(); return end
    local f = level * level * (3 - 2 * level)
    local k = H / 1080
    local titre = mp.get_property_native("user-data/titre") or ""
    if titre == "" then titre = mp.get_property("media-title") or "" end
    local pos, dur = mp.get_property_number("time-pos", 0) or 0, mp.get_property_number("duration", 0) or 0
    local detail = dur > 0 and (clock(pos) .. " sur " .. clock(dur)) or clock(pos)
    local fin = dur > 0 and ("fin à " .. os.date("%H:%M", os.time() + math.max(0, dur - pos) / math.max(0.1, mp.get_property_number("speed", 1))) .. " si tu reprends maintenant") or ""
    local acc = ile.ass(ile.palette().primary, "FFCA9C")
    local x, y = math.floor(W * 0.08), math.floor(H * 0.40)
    local fsL, fsT, fsD = math.floor(20 * k + 0.5), math.floor(60 * k + 0.5), math.floor(28 * k + 0.5)
    local ev = {}
    ev[#ev + 1] = string.format("{\\an7\\pos(0,0)\\bord0\\shad0\\1c&H000000&\\1a%s\\p1}m 0 0 l %d 0 l %d %d l 0 %d{\\p0}", alpha(VEIL * f), W, W, H, H)
    ev[#ev + 1] = string.format("{\\an7\\pos(%d,%d)\\fnAdwaita Sans\\b1\\fs%d\\fsp%d\\bord0\\shad0\\1c&H%s&\\1a%s}EN PAUSE", x, y, fsL, math.floor(5 * k), acc, alpha(f))
    ev[#ev + 1] = string.format("{\\an7\\pos(%d,%d)\\fnAdwaita Sans\\b1\\fs%d\\bord0\\shad2\\1c&HFFFFFF&\\1a%s\\4c&H000000&\\4a%s}%s",
        x, y + math.floor(fsL * 1.7), fsT, alpha(f), alpha(f * 0.55), esc(titre))
    ev[#ev + 1] = string.format("{\\an7\\pos(%d,%d)\\fnAdwaita Sans\\b0\\fs%d\\bord0\\shad1\\1c&HE8E8E8&\\1a%s\\4c&H000000&\\4a%s}%s",
        x, y + math.floor(fsL * 1.7 + fsT * 1.3), fsD, alpha(f * 0.92), alpha(f * 0.5), esc(detail))
    if fin ~= "" then
        ev[#ev + 1] = string.format("{\\an7\\pos(%d,%d)\\fnAdwaita Sans\\b0\\fs%d\\bord0\\shad1\\1c&HBFBFBF&\\1a%s\\4c&H000000&\\4a%s}%s",
            x, y + math.floor(fsL * 1.7 + fsT * 1.3 + fsD * 1.5), fsD, alpha(f * 0.85), alpha(f * 0.45), esc(fin))
    end
    ov.res_x, ov.res_y = W, H
    ov.data = table.concat(ev, "\n")
    ov:update()
end

local function animate()
    if tick then return end
    tick = mp.add_periodic_timer(1 / 30, function()
        local step = (target > level) and (1 / 30) / FADE_IN or (1 / 30) / FADE_OUT
        if target > level then level = math.min(target, level + step) else level = math.max(target, level - step) end
        draw()
        if level == target then tick:kill(); tick = nil end
    end)
end

local function menu_open()
    local t = mp.get_property("user-data/uosc/menu/type")
    return t ~= nil and t ~= "" and t ~= "undefined"
end
local function wanted()
    if not mp.get_property_bool("pause") or not is_video() or menu_open() then return false end
    if opts.focus_required and mp.get_property_native("focused") == false then return false end
    return true
end

local function show(on)
    if on then target = 1 else target = 0 end
    animate()
end

local function reevaluate()
    if delay_timer then delay_timer:kill(); delay_timer = nil end
    if wanted() then
        delay_timer = mp.add_timeout(opts.delay, function() delay_timer = nil; if wanted() then show(true) end end)
    else
        show(false)
    end
end

mp.observe_property("pause", "bool", reevaluate)
mp.observe_property("focused", "native", reevaluate)
mp.observe_property("user-data/uosc/menu/type", "native", reevaluate)
mp.observe_property("current-tracks/video", "native", reevaluate)
-- Un saut de position pendant la pause (déplacement, image par image) efface l'écran, puis il revient après le délai.
mp.observe_property("time-pos", "number", function(_, v)
    if v and last_pos and math.abs(v - last_pos) > 0.04 and mp.get_property_bool("pause") then reevaluate() end
    last_pos = v
end)
mp.register_event("end-file", function() show(false) end)
mp.register_event("shutdown", function() ov:remove() end)
