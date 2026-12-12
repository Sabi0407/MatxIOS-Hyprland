-- voile-barre.lua — dégradé sombre sous la barre du bas et sous le titre du haut, seulement tant qu'ils sont visibles
-- (fondu avec eux) : les contrôles restent lisibles sur les images claires, sans assombrir la vidéo le reste du temps.
-- Dessiné en ASS (bandes d'opacité décroissante), SOUS uosc. Visibilité : user-data/uosc/ui (ajout local dans uosc).
local mp = require "mp"

local N = 36            -- bandes par dégradé
local MAX_BOTTOM = 0.62 -- opacité maximale en bas
local MAX_TOP = 0.42    -- opacité maximale en haut

local ov = mp.create_osd_overlay("ass-events")
ov.z = 1000
local ui = { b = 0, t = 0, bh = 0, th = 0 }
local shown = false

local function is_video()
    local t = mp.get_property_native("current-tracks/video")
    return t ~= nil and not t.albumart and not t.image
end

-- Dégradé de `height` px depuis le bord haut ou bas : opaque au bord, transparent à l'autre bout.
local function gradient(out, W, H, height, maxa, from_bottom)
    for i = 0, N - 1 do
        local ya = math.floor(height * i / N + 0.5)
        local yb = math.floor(height * (i + 1) / N + 0.5)
        if yb > ya then
            local mid = (i + 0.5) / N
            local a = maxa * (1 - mid) ^ 2
            local y0, y1 = ya, yb
            if from_bottom then y0, y1 = H - yb, H - ya end
            out[#out + 1] = string.format(
                "{\\an7\\pos(0,0)\\bord0\\shad0\\1c&H000000&\\1a&H%02X&\\p1}m 0 %d l %d %d l %d %d l 0 %d{\\p0}",
                math.floor((1 - a) * 255 + 0.5), y0, W, y0, W, y1, y1)
        end
    end
end

local function update()
    local W, H = mp.get_osd_size()
    if not W or W <= 0 or H <= 0 or not is_video() or (ui.b <= 0 and ui.t <= 0) then
        if shown then ov:remove(); shown = false end
        return
    end
    local out = {}
    if ui.b > 0 then gradient(out, W, H, math.max(ui.bh * H * 2.4, 0.16 * H), MAX_BOTTOM * ui.b, true) end
    if ui.t > 0 then gradient(out, W, H, math.max(ui.th * H * 2.6, 0.12 * H), MAX_TOP * ui.t, false) end
    ov.res_x, ov.res_y = W, H
    ov.data = table.concat(out, "\n")
    ov:update()
    shown = true
end

mp.observe_property("user-data/uosc/ui", "native", function(_, v)
    if type(v) == "table" then ui = { b = v.b or 0, t = v.t or 0, bh = v.bh or 0, th = v.th or 0 }; update() end
end)
mp.observe_property("osd-dimensions", "native", update)
mp.observe_property("current-tracks/video", "native", update)
mp.register_event("shutdown", function() ov:remove() end)
