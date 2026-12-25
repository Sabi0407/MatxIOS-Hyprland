-- Un scratchpad affiché suit le curseur : quand le focus passe sur un autre écran (souris ou clavier), le scratchpad visible
-- sur l'ancien écran vient s'afficher sur le nouveau. Désactivable : "scratchFollowCursor": false dans flags.json de l'île.
-- Lua natif (zéro process) ; `busy` évite toute réentrance si le déplacement relance un événement de focus.
local busy = false

local function desactive()
    local f = io.open((os.getenv("HOME") or "") .. "/.local/state/dynamique-island/flags.json", "r")
    if not f then return false end
    local t = f:read("a") or ""
    f:close()
    return t:find('"scratchFollowCursor"%s*:%s*false') ~= nil
end

-- À l'événement, hl.get_active_monitor() renvoie encore l'ANCIEN écran : on attend un instant que le focus soit posé.
local function suivre()
    if busy or desactive() then return end
    local ok = pcall(function()
        local fm = hl.get_active_monitor()
        if not fm then return end
        for _, w in ipairs(hl.get_workspaces()) do
            if w.special and w.visible and w.monitor and w.monitor.name ~= fm.name then
                busy = true
                -- toggle_special agit sur l'écran actif : un special visible ailleurs vient s'afficher ici.
                hl.dispatch(hl.dsp.workspace.toggle_special((w.name:gsub("^special:", ""))))
                busy = false
            end
        end
    end)
    if not ok then busy = false end
end

hl.on("monitor.focused", function()
    hl.timer(suivre, { timeout = 40, type = "oneshot" })
end)
