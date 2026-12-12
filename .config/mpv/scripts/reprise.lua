-- reprise.lua
-- À l'ouverture d'un fichier déjà commencé (position restaurée par
-- save-position-on-quit), une carte en bas à droite, aux couleurs matugen de
-- l'île : « Reprise à 12:34 » avec le rappel
--   Retour arrière → recommencer depuis le début
-- La carte disparaît seule après 6 s ; la touche reprend alors son rôle normal.

local SHOW = 6
local MIN_POS = 30

local ov = mp.create_osd_overlay("ass-events")
ov.z = 48
local shown, timer, at = false, nil, 0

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
local function ass(hex) return "&H" .. hex:sub(5, 6) .. hex:sub(3, 4) .. hex:sub(1, 2) .. "&" end

local function fmt(sec)
    sec = math.floor(sec)
    local h, m, s = math.floor(sec / 3600), math.floor(sec % 3600 / 60), sec % 60
    return h > 0 and string.format("%d:%02d:%02d", h, m, s) or string.format("%d:%02d", m, s)
end

local function draw()
    local w, h = mp.get_osd_size()
    if not w or w == 0 then return end
    ov.res_x, ov.res_y = w, h
    local c = palette()
    local s = h / 1080
    local cw, ch, m, r = 400 * s, 72 * s, 40 * s, 18 * s
    local x, y = w - cw - m, h - ch - 120 * s
    local box = string.format(
        "{\\an7\\pos(%d,%d)\\bord0\\shad0\\1c%s\\1a&H10&\\p1}m %d 0 l %d 0 b %d 0 %d 0 %d %d l %d %d b %d %d %d %d %d %d l %d %d b %d %d %d %d 0 %d l 0 %d b 0 %d 0 0 %d 0{\\p0}",
        x, y, ass(c.bg), r, cw - r, cw, 0, cw, r, cw, ch - r, cw, ch, cw, ch, cw - r, ch, r, ch, 0, ch, 0, ch, ch - r, r, r, r)
    local t1 = string.format("{\\an7\\pos(%d,%d)\\fnJetBrainsMono Nerd Font Propo\\fs%d\\bord0\\shad0\\1c%s\\b1}Reprise à {\\1c%s}%s",
        x + 24 * s, y + 12 * s, 25 * s, ass(c.fg), ass(c.acc), fmt(at))
    local t2 = string.format("{\\an7\\pos(%d,%d)\\fnJetBrainsMono Nerd Font Propo\\fs%d\\bord0\\shad0\\1c%s\\b0}Retour arrière : recommencer depuis le début",
        x + 24 * s, y + 42 * s, 17 * s, ass(c.dim))
    ov.data = box .. "\n" .. t1 .. "\n" .. t2
    ov:update()
end

local function hide()
    if timer then timer:kill(); timer = nil end
    if not shown then return end
    shown = false
    ov:remove()
    mp.remove_key_binding("reprise-debut")
end

local function restart()
    hide()
    mp.commandv("no-osd", "seek", "0", "absolute")
    mp.commandv("script-binding", "uosc/flash-timeline")
end

mp.register_event("file-loaded", function()
    hide()
    local pos = mp.get_property_number("time-pos", 0)
    local dur = mp.get_property_number("duration", 0)
    if pos < MIN_POS or (dur > 0 and pos > dur - MIN_POS) then return end
    at = pos
    shown = true
    draw()
    mp.add_forced_key_binding("BS", "reprise-debut", restart)
    timer = mp.add_timeout(SHOW, hide)
end)

mp.observe_property("osd-dimensions", "native", function() if shown then draw() end end)
mp.register_event("end-file", hide)
