-- BOUTON « RÉDUIRE » DES APPLIS (24/12/2026, événement window.minimize de Hyprland 0.57)
-- Sous Hyprland, le bouton « réduire » d'une appli (VSCodium, Firefox, Spotify…) ne faisait rien. La fenêtre part maintenant
-- dans special:minimized, la réserve que l'île affiche en petites icônes (Singletons/HiddenWindows.qml, HiddenTray) : un clic
-- sur l'icône la ramène sur le bureau actif. Une demande inverse (une barre des tâches qui « restaure ») la ramène aussi.
-- Une appli de scratchpad (Spotify, Signal…) réduite masque simplement son scratchpad : elle doit rester dans le sien.

hl.on("window.minimize", function(w, reduire)
    if not w or not w.address then return end
    local ws = (w.workspace and w.workspace.name) or ""
    local cible = "address:" .. w.address
    if reduire then
        if ws == "special:minimized" then return end
        local scratch = ws:match("^special:(.+)$")
        if scratch then
            hl.dispatch(hl.dsp.workspace.toggle_special(scratch))
        else
            hl.dispatch(hl.dsp.window.move({ workspace = "special:minimized", window = cible, follow = false }))
        end
    elseif ws == "special:minimized" then
        local actif = hl.get_active_workspace()
        hl.dispatch(hl.dsp.window.move({ workspace = (actif and actif.id) or 1, window = cible }))
    end
end)
