-- Souris secouée = anneaux autour du curseur (l'île, CursorFinder.qml) pour le retrouver, surtout avec deux écrans.
-- Détection : sur ~0,5 s, un chemin long (> 1400 px) qui revient près de son point de départ avec au moins 3 inversions de
-- sens horizontales. Un geste normal (traverser l'écran) fait un grand déplacement net et aucune inversion : pas de déclenchement.
-- Lua natif : une lecture de la position toutes les 40 ms (30 ms avant le 22/12/2026 : 25 réveils par seconde au lieu de 33), un process seulement quand la secousse est détectée.
-- Désactivable : "cursorFinder": false dans flags.json de l'île.
local PERIODE, FENETRE = 40, 12          -- ms entre deux lectures, nombre de lectures gardées (~0,5 s)
local CHEMIN_MIN, NET_MAX, INVERSIONS = 1400, 350, 3
local PAUSE = 2.0                        -- s minimum entre deux déclenchements
local hist, dernier = {}, 0

local function desactive()
    local f = io.open((os.getenv("HOME") or "") .. "/.local/state/dynamique-island/flags.json", "r")
    if not f then return false end
    local t = f:read("a") or ""
    f:close()
    return t:find('"cursorFinder"%s*:%s*false') ~= nil
end

local function echantillon()
    local ok, p = pcall(hl.get_cursor_pos)
    if not ok or type(p) ~= "table" then return end
    hist[#hist + 1] = { x = p.x, y = p.y }
    if #hist > FENETRE then table.remove(hist, 1) end
    if #hist < FENETRE then return end

    local chemin, inv, sens = 0, 0, 0
    for i = 2, #hist do
        local dx = hist[i].x - hist[i - 1].x
        local dy = hist[i].y - hist[i - 1].y
        chemin = chemin + math.abs(dx) + math.abs(dy)
        if math.abs(dx) > 12 then
            local s = dx > 0 and 1 or -1
            if sens ~= 0 and s ~= sens then inv = inv + 1 end
            sens = s
        end
    end
    local net = math.abs(hist[#hist].x - hist[1].x) + math.abs(hist[#hist].y - hist[1].y)
    if chemin < CHEMIN_MIN or net > NET_MAX or inv < INVERSIONS then return end
    if os.time() - dernier < PAUSE or desactive() then return end
    dernier = os.time()
    hist = {}
    hl.exec_cmd("qs -p ~/.config/quickshell/dynamique-island ipc call dynamique-island findCursor")
end

hl.timer(echantillon, { timeout = PERIODE, type = "repeat" })
