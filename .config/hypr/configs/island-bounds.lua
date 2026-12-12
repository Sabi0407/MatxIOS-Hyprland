-- Bloque les fenêtres flottantes sous la barre de l'île : en les déplaçant vers le haut elles
-- s'arrêtent au bord de la zone réservée (monitor.reserved.top, posée par la barre de l'île).
-- Hyprland ne borne pas le glissement des fenêtres flottantes : on les ramène à la limite
-- toutes les 60 ms (arrêt net pendant le glissement, pas d'effet sur les fenêtres tuilées).
local function clamp()
    for _, w in ipairs(hl.get_windows()) do
        if w.mapped and w.floating and w.fullscreen == 0 then
            local m = w.monitor
            local rsv = m and m.reserved
            local top = m and rsv and (m.y + (rsv.top or 0)) or nil
            if top and top > m.y and w.at.y < top then
                hl.dispatch(hl.dsp.window.move({ x = w.at.x, y = top, window = "address:" .. w.address }))
            end
        end
    end
end

hl.timer(function() pcall(clamp) end, { timeout = 60, type = "repeat" })
