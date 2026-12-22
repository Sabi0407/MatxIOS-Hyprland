-- FLOU ALLÉGÉ QUAND BEAUCOUP DE FENÊTRES SONT VISIBLES
-- Au-delà de SEUIL_HAUT fenêtres visibles (tous écrans), le flou passe à 1 passe et le flou de mouvement ainsi que
-- l'élasticité des fenêtres sont coupés ; on revient aux réglages d'origine dès qu'il n'en reste que SEUIL_BAS.
-- Les valeurs d'origine sont relues au moment d'alléger (donc Réglages › Fenêtres et le profil batterie restent respectés).
-- Un rechargement de la configuration remet tout en place et le décompte reprend.

local SEUIL_HAUT, SEUIL_BAS = 7, 5

local allege, sauve, planifie = false, {}, false

local function visibles()
    local n = 0
    for _, w in ipairs(hl.get_windows({ mapped = true })) do
        if w.visible then n = n + 1 end
    end
    return n
end

local function evaluer()
    planifie = false
    local n = visibles()
    if not allege and n >= SEUIL_HAUT then
        sauve.passes = hl.get_config("decoration.blur.passes")
        sauve.motion = hl.get_config("decoration.motion_blur.enabled")
        sauve.wobble = hl.get_config("decoration.wobble.enabled")
        allege = true
        hl.config({ decoration = { blur = { passes = 1 }, motion_blur = { enabled = false }, wobble = { enabled = false } } })
    elseif allege and n <= SEUIL_BAS then
        allege = false
        hl.config({ decoration = {
            blur        = { passes = sauve.passes or 3 },
            motion_blur = { enabled = sauve.motion ~= false },
            wobble      = { enabled = sauve.wobble ~= false },
        } })
    end
end

-- Regroupe les rafales d'évènements (ouverture de plusieurs fenêtres d'un coup, changement de bureau) en un seul décompte.
local function planifier()
    if planifie then return end
    planifie = true
    hl.timer(evaluer, { timeout = 500, type = "oneshot" })
end

for _, ev in ipairs({ "window.open", "window.close", "window.move_to_workspace", "workspace.active", "monitor.layout_changed" }) do
    hl.on(ev, planifier)
end
planifier()
