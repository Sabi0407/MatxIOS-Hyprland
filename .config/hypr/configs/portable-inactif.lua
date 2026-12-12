-- Portable en veille douce quand on travaille sur l'écran externe : après 5 min avec le focus sur l'externe (curseur sur l'externe
-- compris, le focus suit la souris), le rétroéclairage du portable tombe à 1 ; il revient à sa valeur dès que le focus
-- retourne sur le portable. Rien ne se passe sans externe actif, ni quand le portable est éteint (capot fermé / externe seul).
-- Désactivable : "portableAutoDim": false dans flags.json de l'île. Lua natif ; seul portable-dim.sh est lancé, aux deux transitions (il ne garde jamais une luminosité quasi nulle).
local PORTABLE = "eDP-1"
local DELAI    = 300   -- secondes sur l'externe avant d'éteindre (5 min)
local PERIODE  = 5     -- pas de la minuterie (s)
local ecoule, assombri = 0, false

local function desactive()
    local f = io.open((os.getenv("HOME") or "") .. "/.local/state/dynamique-island/flags.json", "r")
    if not f then return false end
    local t = f:read("a") or ""
    f:close()
    return t:find('"portableAutoDim"%s*:%s*false') ~= nil
end

local function restaurer()
    if assombri then
        assombri = false
        hl.exec_cmd("~/.config/Scripts/system/alimentation/portable-dim.sh restore")
    end
    ecoule = 0
end

local function verifier()
    local ok = pcall(function()
        local fm, p = hl.get_active_monitor(), hl.get_monitor(PORTABLE)
        local travaille_sur_externe = fm and p and fm.name ~= PORTABLE and p.enabled ~= false and not desactive()
        if not travaille_sur_externe then return restaurer() end
        ecoule = ecoule + PERIODE
        if ecoule >= DELAI and not assombri then
            assombri = true
            hl.exec_cmd("~/.config/Scripts/system/alimentation/portable-dim.sh dim")
        end
    end)
    if not ok then ecoule = 0 end
end

hl.timer(verifier, { timeout = PERIODE * 1000, type = "repeat" })
-- Retour immédiat : à l'événement le moniteur actif est encore l'ancien, on laisse 40 ms au focus.
hl.on("monitor.focused", function()
    hl.timer(function()
        local ok, fm = pcall(hl.get_active_monitor)
        if ok and fm and fm.name == PORTABLE then restaurer() end
    end, { timeout = 40, type = "oneshot" })
end)
