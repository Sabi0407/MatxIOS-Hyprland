-- DISPOSITIONS MAISON EN LUA (24/12/2026, hl.layout.register de Hyprland 0.57)
-- « grille » (nom pour Hyprland : lua:grille) : toutes les fenêtres tuilées en cases égales, 2×2, 3×2, 3×3…, la dernière rangée
-- se partageant toute la largeur. Pratique pour un bureau de supervision (Kuma, terminaux SSH du homelab, journaux).
-- Disposition par défaut (look.lua, Réglages › Fenêtres) ; les autres se choisissent avec Super+Y, mémorisées par bureau.
-- Doit être chargé AVANT workspaces.lua, qui rejoue la disposition mémorisée de chaque bureau.

hl.layout.register("grille", {
    recalculate = function(ctx)
        local n = #ctx.targets
        if n == 0 then return end
        local cols = math.ceil(math.sqrt(n))
        local rangs = math.ceil(n / cols)
        local zone = ctx.area
        local h = zone.h / rangs
        for i, cible in ipairs(ctx.targets) do
            local rang = (i - 1) // cols
            local dans_rang = (rang == rangs - 1) and (n - cols * (rangs - 1)) or cols
            local col = (i - 1) % cols
            local w = zone.w / dans_rang
            cible:place({ x = zone.x + col * w, y = zone.y + rang * h, w = w, h = h })
        end
    end,
})
