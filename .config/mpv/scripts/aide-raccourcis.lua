-- aide-raccourcis.lua — panneau d'aide (touche ?) : les raccourcis classés du plus utile au moins utile, en trois colonnes
-- (Essentiel · Fréquent · Avancé), style Material 3 : carte arrondie sur voile sombre, touches en pastilles tonales, accent
-- de la palette de l'île. Fondu + légère montée à l'ouverture. Se ferme avec ?, Échap, Entrée, Espace, q, F1 ou un clic.
-- La liste est tenue ici (SECTIONS) : si tu changes input.conf, change-la aussi.
--   script-binding aide_raccourcis/aide-toggle
package.path = mp.command_native({"expand-path", "~~/script-modules/?.lua;"}) .. package.path
local mp = require "mp"
local ile = require "ile"

-- Chaque ligne : { touches, libellé }. Libellés ≤ ~24 caractères (la colonne est étroite).
local SECTIONS = {
    { titre = "ESSENTIEL", sous = "à connaître", rows = {
        { "Espace",   "Pause / lecture" },
        { "← →",      "Reculer / avancer 10 s" },
        { "↑ ↓",      "Volume" },
        { "M",        "Couper le son" },
        { "F",        "Plein écran" },
        { "Échap",    "Sortir du plein écran" },
        { "Q",        "Quitter" },
        { "Maj+Q",    "Quitter et mémoriser" },
    } },
    { titre = "FRÉQUENT", sous = "au quotidien", rows = {
        { "A",        "Piste audio suivante" },
        { "Maj+← →",  "Reculer / avancer 1 min" },
        { "N",        "Chapitre suivant" },
        { "Maj+N",    "Chapitre précédent" },
        { "[  ]",     "Vitesse − / +" },
        { "{  }",     "Vitesse ÷2 / ×2" },
        { "⌫",        "Vitesse normale" },
        { "Ctrl+P",   "Liste de lecture" },
        { "Alt+S",    "Sous-titres en ligne" },
    } },
    { titre = "AVANCÉ", sous = "pour aller plus loin", rows = {
        { "I",           "Statistiques" },
        { "Alt+D",       "Égaliser les dialogues" },
        { "Alt+N",       "Mode nuit" },
        { "Alt+B",       "Fond flou" },
        { "Alt+1  2",    "Zoom + / −" },
        { "Alt+0",       "Zoom normal" },
        { "Ctrl+Maj+S",  "Capture d'écran" },
        { "Alt+P",       "Image dans l'image" },
        { "Alt+F",       "Pause hors focus" },
        { "Ctrl+Maj+G",  "Moteur vidéo alternatif" },
    } },
}

local ov = mp.create_osd_overlay("ass-events")
ov.z = 1000
local level, target, timer = 0, 0, nil
local open = false

local function alpha(f) return string.format("&H%02X&", math.floor((1 - math.max(0, math.min(1, f))) * 255 + 0.5)) end
local function esc(s) return (s:gsub("\\", "\\\\"):gsub("{", "\\{"):gsub("}", "\\}")) end
local function ulen(s) return select(2, s:gsub("[^\128-\191]", "")) end

-- Rectangle arrondi en dessin ASS (coordonnées absolues).
local function rr(x, y, w, h, r)
    r = math.min(r, w / 2, h / 2)
    local c = r * 0.5523
    local function p(a, b) return string.format("%d %d", math.floor(a + 0.5), math.floor(b + 0.5)) end
    return table.concat({
        "m " .. p(x + r, y),
        "l " .. p(x + w - r, y),
        "b " .. p(x + w - r + c, y) .. " " .. p(x + w, y + r - c) .. " " .. p(x + w, y + r),
        "l " .. p(x + w, y + h - r),
        "b " .. p(x + w, y + h - r + c) .. " " .. p(x + w - r + c, y + h) .. " " .. p(x + w - r, y + h),
        "l " .. p(x + r, y + h),
        "b " .. p(x + r - c, y + h) .. " " .. p(x, y + h - r + c) .. " " .. p(x, y + h - r),
        "l " .. p(x, y + r),
        "b " .. p(x, y + r - c) .. " " .. p(x + r - c, y) .. " " .. p(x + r, y),
    }, " ")
end

local function draw()
    local W, H = mp.get_osd_size()
    if not W or W <= 0 or level <= 0.005 then ov:remove(); return end
    local f = level * level * (3 - 2 * level)
    local k = math.min(H / 1080, W / 1700)
    local pal = ile.palette()
    local acc  = ile.ass(pal.primary, "FFCA9C")
    local card = ile.ass(pal.surface_container_high, "1D1C1C")
    local edge = ile.ass(pal.outline_variant, "2F2F2F")
    local ink  = ile.ass(pal.on_surface, "E3E3E3")
    local dim  = "B8B8B8"
    local onacc = ile.ass(pal.on_primary_container, "000000")

    local PAD, GAP, ROW, HEAD = 52 * k, 44 * k, 50 * k, 70 * k
    local TOP = 118 * k
    local maxrows = 0
    for _, s in ipairs(SECTIONS) do maxrows = math.max(maxrows, #s.rows) end
    local cw = 1560 * k
    local ch = TOP + HEAD + maxrows * ROW + 78 * k
    local x0 = (W - cw) / 2
    local y0 = (H - ch) / 2 + (1 - f) * 18 * k
    local ev = {}
    local function add(s) ev[#ev + 1] = s end
    local function shape(path, col, a, extra)
        add(string.format("{\\an7\\pos(0,0)\\bord0\\shad0%s\\1c&H%s&\\1a%s\\p1}%s{\\p0}", extra or "", col, alpha(a), path))
    end

    -- voile + ombre douce + carte
    shape(string.format("m 0 0 l %d 0 l %d %d l 0 %d", W, W, H, H), "000000", 0.58 * f)
    shape(rr(x0, y0 + 16 * k, cw, ch, 36 * k), "000000", 0.50 * f, "\\blur" .. math.floor(26 * k))
    add(string.format("{\\an7\\pos(0,0)\\bord%.1f\\3c&H%s&\\3a%s\\shad0\\1c&H%s&\\1a%s\\p1}%s{\\p0}",
        1.5 * k, edge, alpha(f), card, alpha(f), rr(x0, y0, cw, ch, 36 * k)))

    -- en-tête
    local hx, hy = x0 + PAD, y0 + 56 * k
    shape(rr(hx, hy - 24 * k, 48 * k, 48 * k, 24 * k), acc, 0.20 * f)
    add(string.format("{\\an5\\pos(%d,%d)\\fnAdwaita Sans\\b1\\fs%d\\bord0\\shad0\\1c&H%s&\\1a%s}?",
        hx + 24 * k, hy + 1 * k, math.floor(30 * k), acc, alpha(f)))
    add(string.format("{\\an4\\pos(%d,%d)\\fnAdwaita Sans\\b1\\fs%d\\bord0\\shad0\\1c&H%s&\\1a%s}Raccourcis clavier",
        hx + 68 * k, hy, math.floor(34 * k), ink, alpha(f)))
    add(string.format("{\\an6\\pos(%d,%d)\\fnAdwaita Sans\\b0\\fs%d\\bord0\\shad0\\1c&H%s&\\1a%s}classés du plus utile au moins utile",
        x0 + cw - PAD, hy, math.floor(22 * k), dim, alpha(f * 0.85)))
    shape(rr(x0 + PAD, y0 + TOP - 22 * k, cw - 2 * PAD, math.max(1, math.floor(1.5 * k)), 1), edge, f)

    -- colonnes
    local colw = (cw - 2 * PAD - 2 * GAP) / #SECTIONS
    local FS_KEY, FS_LAB = math.floor(21 * k + 0.5), math.floor(23 * k + 0.5)
    for i, s in ipairs(SECTIONS) do
        local cx = x0 + PAD + (i - 1) * (colw + GAP)
        local cy = y0 + TOP
        -- pastille numérotée + titre + sous-titre
        shape(rr(cx, cy + 4 * k, 34 * k, 34 * k, 17 * k), acc, f)
        add(string.format("{\\an5\\pos(%d,%d)\\fnAdwaita Sans\\b1\\fs%d\\bord0\\shad0\\1c&H%s&\\1a%s}%d",
            cx + 17 * k, cy + 22 * k, math.floor(21 * k), onacc, alpha(f), i))
        add(string.format("{\\an4\\pos(%d,%d)\\fnAdwaita Sans\\b1\\fs%d\\fsp%d\\bord0\\shad0\\1c&H%s&\\1a%s}%s",
            cx + 46 * k, cy + 22 * k, math.floor(23 * k), math.floor(2 * k), acc, alpha(f), esc(s.titre)))
        add(string.format("{\\an6\\pos(%d,%d)\\fnAdwaita Sans\\b0\\fs%d\\bord0\\shad0\\1c&H%s&\\1a%s}%s",
            cx + colw, cy + 22 * k, math.floor(19 * k), dim, alpha(f * 0.8), esc(s.sous)))
        -- largeur commune des pastilles de la colonne
        local kw = 0
        for _, r in ipairs(s.rows) do kw = math.max(kw, ulen(r[1]) * FS_KEY * 0.64) end
        kw = kw + 30 * k
        for j, r in ipairs(s.rows) do
            local ry = cy + HEAD + (j - 1) * ROW
            local mid = ry + ROW / 2
            shape(rr(cx, mid - 18 * k, kw, 36 * k, 18 * k), acc, 0.17 * f)
            add(string.format("{\\an5\\pos(%d,%d)\\fnAdwaita Sans\\b1\\fs%d\\bord0\\shad0\\1c&H%s&\\1a%s}%s",
                cx + kw / 2, mid + 1 * k, FS_KEY, acc, alpha(f), esc(r[1])))
            add(string.format("{\\an4\\pos(%d,%d)\\fnAdwaita Sans\\b0\\fs%d\\bord0\\shad0\\1c&H%s&\\1a%s}%s",
                cx + kw + 18 * k, mid, FS_LAB, ink, alpha(f), esc(r[2])))
        end
    end

    -- pied
    add(string.format("{\\an5\\pos(%d,%d)\\fnAdwaita Sans\\b0\\fs%d\\bord0\\shad0\\1c&H%s&\\1a%s}Souris : clic droit = pause · Maj + clic droit = menu     ·     ? ou Échap pour fermer",
        x0 + cw / 2, y0 + ch - 40 * k, math.floor(21 * k), dim, alpha(f * 0.85)))

    ov.res_x, ov.res_y = W, H
    ov.data = table.concat(ev, "\n")
    ov:update()
end

local function step()
    local dt = 0.016
    local speed = target > level and (1 / 0.22) or (1 / 0.15)
    if target > level then level = math.min(target, level + dt * speed)
    else level = math.max(target, level - dt * speed) end
    draw()
    if level == target and timer then
        timer:kill(); timer = nil
        if target == 0 then ov:remove() end
    end
end

local KEYS = { "ESC", "?", "ENTER", "SPACE", "q", "F1", "MBTN_LEFT", "MBTN_RIGHT" }
local function close()
    if not open then return end
    open = false
    for _, key in ipairs(KEYS) do mp.remove_key_binding("aide-" .. key) end
    target = 0
    if not timer then timer = mp.add_periodic_timer(0.016, step) end
end
local function show()
    if open then return end
    open = true
    for _, key in ipairs(KEYS) do mp.add_forced_key_binding(key, "aide-" .. key, close) end
    target = 1
    if not timer then timer = mp.add_periodic_timer(0.016, step) end
end

mp.add_key_binding(nil, "aide-toggle", function() if open then close() else show() end end)
mp.observe_property("osd-dimensions", "native", function() if level > 0 then draw() end end)
mp.observe_property("user-data/uosc/menu/type", "native", function(_, v) if v and v ~= "" then close() end end)
