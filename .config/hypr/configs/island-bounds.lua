-- Bloque les fenêtres flottantes sous la barre de l'île : en les déplaçant vers le haut elles
-- s'arrêtent au bord de la zone réservée (monitor.reserved.top, posée par la barre de l'île).
-- Hyprland ne borne pas le glissement des fenêtres flottantes : on les ramène à la limite
-- toutes les 60 ms (arrêt net pendant le glissement, pas d'effet sur les fenêtres tuilées).
-- La minuterie ne tourne que si une fenêtre flottante est visible : sans elle, le processeur n'est plus
-- réveillé 16 fois par seconde pour rien (22/12/2026).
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

local minuterie = hl.timer(function() pcall(clamp) end, { timeout = 60, type = "repeat" })

local function flottante_visible()
    for _, w in ipairs(hl.get_windows({ mapped = true, floating = true })) do
        if w.visible then return true end
    end
    return false
end

-- Juste après un événement, l'état n'est pas toujours posé : on réévalue un instant plus tard.
-- En cas d'erreur, la minuterie reste allumée (comportement d'avant).
local function reevaluer()
    hl.timer(function()
        local ok, oui = pcall(flottante_visible)
        minuterie:set_enabled((not ok) or oui)
    end, { timeout = 50, type = "oneshot" })
end

for _, ev in ipairs({ "window.open", "window.close", "window.destroy", "window.update_state",
                      "window.move_to_workspace", "workspace.active", "workspace.special_active",
                      "monitor.layout_changed" }) do
    hl.on(ev, reevaluer)
end
reevaluer()
