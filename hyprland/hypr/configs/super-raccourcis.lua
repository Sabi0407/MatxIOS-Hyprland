-- MAINTENIR SUPER = CARTE DES RACCOURCIS (22/12/2026, événement de touche Lua de Hyprland 0.56)
-- Super gardé seul DELAI ms : la carte des raccourcis de l'île s'ouvre (comme Super+Alt+X) ; elle se ferme au relâchement.
-- Annulé si une autre touche est pressée entre-temps (raccourci normal) ou si le curseur a bougé de plus de BOUGE px
-- (Super+clic pour déplacer ou redimensionner une fenêtre). Une autre touche pendant que la carte est ouverte la laisse
-- à l'île (Super+Tab la remplace par le lanceur, etc.) : le relâchement ne ferme alors plus rien.
-- Codes : xkb (evdev + 8), Super gauche 133, Super droit 134.
local SUPER = { [133] = true, [134] = true }
local DELAI, BOUGE = 1000, 30

local jeton, ouverte, depart = 0, false, nil

local function curseur()
    local ok, p = pcall(hl.get_cursor_pos)
    return ok and type(p) == "table" and p or nil
end

hl.on("input.keyboard.key", function(code, _, appuye)
    if SUPER[code] then
        jeton = jeton + 1
        if appuye == 1 then
            local mien = jeton
            depart = curseur()
            hl.timer(function()
                if jeton ~= mien then return end
                local p = curseur()
                if depart and p and math.abs(p.x - depart.x) + math.abs(p.y - depart.y) > BOUGE then return end
                ouverte = true
                hl.dispatch(hl.dsp.event('ile page "" raccourcis'))
            end, { timeout = DELAI, type = "oneshot" })
        elseif ouverte then
            ouverte = false
            hl.dispatch(hl.dsp.event("ile hide"))
        end
    elseif appuye == 1 then
        jeton = jeton + 1
        ouverte = false
    end
end)
