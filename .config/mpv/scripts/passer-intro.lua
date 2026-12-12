-- passer-intro.lua
-- Quand la lecture entre dans un chapitre d'intro ou de générique (titre du
-- chapitre : Opening, Intro, OP, Ending, Credits, Générique…), une carte
-- « Passer l'intro » apparaît en bas à droite, aux couleurs matugen de l'île :
--   Entrée → sauter au chapitre suivant
--   la carte disparaît seule à la fin du chapitre ou après 12 s.
-- script-binding passer-intro/passer : le bouton des contrôles uosc
-- (uosc.conf) ; dans une intro/un générique il la saute, sinon il passe au
-- chapitre suivant.

local SHOW_MAX = 12

local OPENING = { "opening", "intro", "ouverture", "^op$", "^op ", "^op%d", "オープニング" }
local ENDING = { "ending", "credits", "crédits", "generique", "générique", "outro", "^ed$", "^ed ", "^ed%d", "エンディング" }

local ov = mp.create_osd_overlay("ass-events")
ov.z = 49
local shown, kind, timer = false, "", nil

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

local function match(title, list)
    local t = (title or ""):lower()
    for _, pat in ipairs(list) do
        if t:find(pat) then return true end
    end
    return false
end

-- Titre vide, horodatage (« 00:00:33.575 ») ou « Chapter 3 » : pas de nom.
local function unnamed(title)
    title = title or ""
    return title == "" or title:match("^[%d:%.]+$") ~= nil or title:lower():match("^chap[%a]*%s*%d+$") ~= nil
end

local function chapter_kind()
    local i = mp.get_property_number("chapter", -1)
    if i < 0 then return "" end
    local title = mp.get_property("chapter-list/" .. i .. "/title", "")
    if match(title, OPENING) then return "intro" end
    if match(title, ENDING) then return "generique" end
    -- Chapitres sans nom (South Park…) : un tout premier chapitre court
    -- (≤ 100 s) d'un épisode d'au moins 15 min est le générique d'ouverture.
    if unnamed(title) and i == 0 then
        local count = mp.get_property_number("chapter-list/count", 0)
        local nxt = mp.get_property_number("chapter-list/1/time", 0)
        local dur = mp.get_property_number("duration", 0)
        if count >= 3 and nxt > 5 and nxt <= 100 and dur >= 900 then return "intro" end
    end
    -- … et un dernier chapitre court (≤ 120 s) à la fin, le générique de fin.
    if unnamed(title) then
        local count = mp.get_property_number("chapter-list/count", 0)
        local start = mp.get_property_number("chapter-list/" .. i .. "/time", 0)
        local dur = mp.get_property_number("duration", 0)
        local len = dur - start
        if count >= 3 and i == count - 1 and len > 5 and len <= 120 and dur >= 900 then return "generique" end
    end
    return ""
end

local function draw()
    local w, h = mp.get_osd_size()
    if not w or w == 0 then return end
    ov.res_x, ov.res_y = w, h
    local c = palette()
    local s = h / 1080
    local cw, ch, m, r = 330 * s, 72 * s, 40 * s, 18 * s
    local x, y = w - cw - m, h - ch - 120 * s
    local box = string.format(
        "{\\an7\\pos(%d,%d)\\bord0\\shad0\\1c%s\\1a&H10&\\p1}m %d 0 l %d 0 b %d 0 %d 0 %d %d l %d %d b %d %d %d %d %d %d l %d %d b %d %d %d %d 0 %d l 0 %d b 0 %d 0 0 %d 0{\\p0}",
        x, y, ass(c.bg), r, cw - r, cw, 0, cw, r, cw, ch - r, cw, ch, cw, ch, cw - r, ch, r, ch, 0, ch, 0, ch, ch - r, r, r, r)
    local pos, count = mp.get_property_number("playlist-pos", -1), mp.get_property_number("playlist-count", 0)
    local label = kind == "intro" and "Passer l'intro"
        or (pos >= 0 and pos + 1 < count and "Épisode suivant" or "Passer le générique")
    local t1 = string.format("{\\an7\\pos(%d,%d)\\fnJetBrainsMono Nerd Font Propo\\fs%d\\bord0\\shad0\\1c%s\\b1}%s  {\\1c%s}󰒭",
        x + 24 * s, y + 12 * s, 25 * s, ass(c.fg), label, ass(c.acc))
    local t2 = string.format("{\\an7\\pos(%d,%d)\\fnJetBrainsMono Nerd Font Propo\\fs%d\\bord0\\shad0\\1c%s\\b0}Entrée",
        x + 24 * s, y + 42 * s, 17 * s, ass(c.dim))
    ov.data = box .. "\n" .. t1 .. "\n" .. t2
    ov:update()
end

local function hide()
    if timer then timer:kill(); timer = nil end
    if not shown then return end
    shown = false
    ov:remove()
    mp.remove_key_binding("passer-intro-go")
end

local function skip()
    local k = shown and kind or chapter_kind()
    hide()
    -- Générique de fin avec un épisode après : on y passe directement.
    local pos, count = mp.get_property_number("playlist-pos", -1), mp.get_property_number("playlist-count", 0)
    if k == "generique" and pos >= 0 and pos + 1 < count then
        mp.commandv("playlist-next", "force")
        return
    end
    mp.commandv("no-osd", "add", "chapter", "1")
    mp.commandv("script-binding", "uosc/flash-timeline")
end

local function show(k)
    mp.msg.verbose("carte " .. k)
    kind = k
    shown = true
    draw()
    mp.add_forced_key_binding("ENTER", "passer-intro-go", skip)
    if timer then timer:kill() end
    timer = mp.add_timeout(SHOW_MAX, hide)
end

mp.observe_property("chapter", "number", function()
    hide()
    local k = chapter_kind()
    if k ~= "" and not mp.get_property_bool("pause") then show(k) end
end)

mp.observe_property("osd-dimensions", "native", function() if shown then draw() end end)
mp.register_event("end-file", hide)
mp.add_key_binding(nil, "passer", skip)
