-- reprise.lua
-- À l'ouverture d'un fichier déjà commencé (position restaurée par save-position-on-quit),
-- une carte en bas à droite, aux couleurs matugen de l'île : « Reprise à 12:34 ».
--   Entrée          → continuer (ferme la carte)
--   Retour arrière  → recommencer depuis le début
-- Détails :
--   - la lecture repasse BACK secondes avant la position sauvée, pour retrouver le fil ;
--   - un trait se vide sur la carte pendant SHOW secondes (temps restant avant qu'elle disparaisse) ;
--   - la carte glisse depuis la droite en apparaissant et repart de même ;
--   - un repère est posé sur la barre de temps d'uosc (propriété user-data/reprise/pos, lue par
--     elements/Timeline.lua, patch local) à l'endroit de la reprise, pour y revenir après un saut ;
--   - REPRISE_DUMP=fichier écrit le dernier dessin ASS (essais hors ligne).
-- Les touches ne sont prises que tant que la carte est affichée ; ensuite elles reprennent leur rôle normal.

local SHOW = 6
local MIN_POS = 30
local BACK = 5
local T_IN, T_OUT = 0.38, 0.22

local ov = mp.create_osd_overlay("ass-events")
ov.z = 48
local shown, closing, timer = false, false, nil
local t0, tc = 0, 0
local at = 0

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
local function alpha(v) return string.format("&H%02X&", math.max(0, math.min(255, math.floor(v + 0.5)))) end

local function fmt(sec)
    sec = math.floor(sec)
    local h, m, s = math.floor(sec / 3600), math.floor(sec % 3600 / 60), sec % 60
    return h > 0 and string.format("%d:%02d:%02d", h, m, s) or string.format("%d:%02d", m, s)
end

-- Rectangle aux coins arrondis en dessin ASS (courbes de Bézier, points de contrôle à 0,4477·r du coin).
local function rounded(w, h, r)
    local k = r * 0.4477
    local function pts(...)
        local t = {}
        for _, v in ipairs({...}) do t[#t + 1] = string.format("%.1f", v) end
        return table.concat(t, " ")
    end
    return table.concat({
        "m " .. pts(r, 0),
        "l " .. pts(w - r, 0),
        "b " .. pts(w - k, 0, w, k, w, r),
        "l " .. pts(w, h - r),
        "b " .. pts(w, h - k, w - k, h, w - r, h),
        "l " .. pts(r, h),
        "b " .. pts(k, h, 0, h - k, 0, h - r),
        "l " .. pts(0, r),
        "b " .. pts(0, k, k, 0, r, 0),
    }, " ")
end

local T1 = "Reprise à "
local K1, L1, K2, L2 = "Entrée", " : continuer  ·  ", "Retour arrière", " : début"

local function nchars(str)
    local n = 0
    for _ in str:gmatch("[%z\1-\127\194-\244]") do n = n + 1 end
    return n
end

local function draw()
    local w, h = mp.get_osd_size()
    if not w or w == 0 then return end
    ov.res_x, ov.res_y = w, h
    local now = mp.get_time()
    local e = now - t0
    local inP = math.min(1, e / T_IN)
    local ease = 1 - (1 - inP) ^ 3
    local outP = closing and math.min(1, (now - tc) / T_OUT) or 0
    local vis = ease * (1 - outP)
    local c = palette()
    local s = h / 1080
    local f1, f2 = 25 * s, 17 * s
    -- Largeur d'après le texte (police proportionnelle : ~0,5 em par caractère en 17 px).
    local timeTxt = fmt(at)
    local w1 = (nchars(T1) + #timeTxt) * 0.56 * f1
    local w2 = nchars(K1 .. L1 .. K2 .. L2) * 0.5 * f2
    local pad, m = 26 * s, 40 * s
    local cw = math.min(math.max(w1, w2) + 2 * pad, w - 2 * m)
    local ch, r = 84 * s, 18 * s
    -- Glisse depuis la droite en entrant, repart vers la droite en sortant.
    local slide = (1 - ease) * 56 * s + outP * 36 * s
    local x, y = w - cw - m + slide, h - ch - 120 * s
    local aT = 255 * (1 - vis)
    local aBox = 16 + (255 - 16) * (1 - vis)
    local base = string.format("{\\an7\\bord0\\shad0\\fnJetBrainsMono Nerd Font Propo")
    local box = string.format("{\\an7\\pos(%.1f,%.1f)\\bord0\\shad0\\1c%s\\1a%s\\p1}%s{\\p0}",
        x, y, ass(c.bg), alpha(aBox), rounded(cw, ch, r))
    local t1 = string.format("%s\\pos(%.1f,%.1f)\\fs%d\\1a%s\\1c%s\\b1}%s{\\1c%s}%s",
        base, x + pad, y + 12 * s, f1, alpha(aT), ass(c.fg), T1, ass(c.acc), timeTxt)
    local t2 = string.format("%s\\pos(%.1f,%.1f)\\fs%d\\1a%s\\b0\\1c%s}%s{\\1c%s}%s{\\1c%s}%s{\\1c%s}%s",
        base, x + pad, y + 43 * s, f2, alpha(aT), ass(c.fg), K1, ass(c.dim), L1, ass(c.fg), K2, ass(c.dim), L2)
    -- Trait de temps restant : piste discrète + remplissage qui se vide de droite à gauche.
    local bw, bh = cw - 2 * pad, 3 * s
    local by = y + ch - 15 * s
    local frac = math.max(0, 1 - e / SHOW)
    local parts = { box, t1, t2 }
    local function bar(width, col, a)
        if width < bh then return end
        parts[#parts + 1] = string.format("{\\an7\\pos(%.1f,%.1f)\\bord0\\shad0\\1c%s\\1a%s\\p1}%s{\\p0}",
            x + pad, by, ass(col), alpha(a), rounded(width, bh, bh / 2))
    end
    bar(bw, c.dim, 255 - (255 - 200) * vis)
    bar(bw * frac, c.acc, aT)
    ov.data = table.concat(parts, "\n")
    local dump = os.getenv("REPRISE_DUMP")
    if dump then local f = io.open(dump, "w"); if f then f:write(ov.data, "\n"); f:close() end end
    ov:update()
end

local function release_keys()
    mp.remove_key_binding("reprise-debut")
    mp.remove_key_binding("reprise-ok")
    mp.remove_key_binding("reprise-ok-kp")
end

local function finish()
    if timer then timer:kill(); timer = nil end
    release_keys()
    if shown then ov:remove() end
    shown, closing = false, false
end

-- Fermeture douce : les touches sont rendues tout de suite, la carte glisse puis disparaît.
local function close()
    if not shown or closing then return end
    closing = true
    tc = mp.get_time()
    release_keys()
end

local function tick()
    if not shown then return end
    local now = mp.get_time()
    if closing then
        if now - tc >= T_OUT then finish(); return end
    elseif now - t0 >= SHOW then
        close()
    end
    draw()
end

local function restart()
    mp.commandv("no-osd", "seek", "0", "absolute")
    mp.set_property_native("user-data/reprise/pos", -1)
    close()
    mp.commandv("script-binding", "uosc/flash-timeline")
end

local function accept()
    close()
    mp.commandv("script-binding", "uosc/flash-timeline")
end

mp.register_event("file-loaded", function()
    finish()
    mp.set_property_native("user-data/reprise/pos", -1)
    local pos = mp.get_property_number("time-pos", 0)
    local dur = mp.get_property_number("duration", 0)
    if pos < MIN_POS or (dur > 0 and pos > dur - MIN_POS) then return end
    -- Quelques secondes avant le point sauvé, pour reprendre le fil.
    at = math.max(0, pos - BACK)
    mp.commandv("no-osd", "seek", tostring(at), "absolute+exact")
    mp.set_property_native("user-data/reprise/pos", at)
    shown, closing = true, false
    t0 = mp.get_time()
    mp.add_forced_key_binding("BS", "reprise-debut", restart)
    mp.add_forced_key_binding("ENTER", "reprise-ok", accept)
    mp.add_forced_key_binding("KP_ENTER", "reprise-ok-kp", accept)
    draw()
    timer = mp.add_periodic_timer(1 / 30, tick)
end)

mp.observe_property("osd-dimensions", "native", function() if shown then draw() end end)
mp.register_event("end-file", function()
    finish()
    mp.set_property_native("user-data/reprise/pos", -1)
end)
