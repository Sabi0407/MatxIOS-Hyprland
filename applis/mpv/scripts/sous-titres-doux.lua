-- sous-titres-doux.lua — les sous-titres montent EN DOUCEUR quand la barre d'uosc apparaît (et redescendent avec elle),
-- au lieu de passer dessous ou de s'y superposer. La visibilité et la hauteur de la barre viennent de
-- user-data/uosc/ui (ajout local dans scripts/uosc/lib/utils.lua : à refaire après une mise à jour d'uosc).
-- Agit sur sub-margin-y, donc sur les sous-titres texte (SRT…) ; les sous-titres ASS (fansubs) gardent leur propre marge.
local mp = require "mp"

local base = mp.get_property_number("sub-margin-y", 22)   -- marge voulue sans barre (mpv.conf, profils)
local last = base                                         -- dernière valeur posée par ce script
local ui = { b = 0, bh = 0 }

local function update()
    local target = base
    if ui.b > 0 and ui.bh > 0 then
        local need = ui.bh * 720 + 12                      -- hauteur de la barre en unités 720p, plus un peu d'air
        if need > base then target = base + (need - base) * ui.b end
    end
    target = math.floor(target * 2 + 0.5) / 2
    if target ~= last then
        last = target
        mp.set_property_number("sub-margin-y", target)
    end
end

-- Un changement qui ne vient pas de nous (profil, mpv.conf, console) devient la nouvelle marge de base.
mp.observe_property("sub-margin-y", "number", function(_, v)
    if v and v ~= last then base = v; last = v; update() end
end)
mp.observe_property("user-data/uosc/ui", "native", function(_, v)
    if type(v) == "table" then ui = { b = v.b or 0, bh = v.bh or 0 }; update() end
end)
