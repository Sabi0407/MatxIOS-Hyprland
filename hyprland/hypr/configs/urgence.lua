-- FENÊTRE EN URGENCE : QUAND UNE APPLI DEMANDE TON ATTENTION (Signal, Discord, terminal fini…), SA BORDURE CLIGNOTE
-- quatre fois dans une couleur à l'opposé de l'accent, puis le clignotement s'arrête (ou dès que tu lui donnes le focus).
-- La couleur vient de HYPR_COULEURS.urgence, écrite par generate-hyprland-colors.sh (repli : orange).

local COULEUR = "rgba(ffa040ff)"
local CLIGNOTEMENTS, DEMI_PERIODE = 4, 450   -- ms

local actifs = {}   -- adresse → vrai tant qu'on clignote

local function poser(adresse, valeur)
    hl.dispatch(hl.dsp.window.set_prop({ prop = "inactive_border_color", value = valeur, window = "address:" .. adresse }))
    -- Une fenêtre sans bordure (seule sur son bureau : règle seule-sans-bordure) en reçoit une le temps du clignotement, de la
    -- même épaisseur que les autres (22/12/2026). Avant le 24/12/2026 : 2 px fixes, alors que la bordure normale fait 3 px,
    -- donc 3 → 2 → 3 px et l'appli redimensionnée à chaque clignotement.
    local epaisseur = math.max(2, tonumber((hl.get_config("general.border_size"))) or 2)
    hl.dispatch(hl.dsp.window.set_prop({ prop = "border_size", value = (valeur == "unset") and "unset" or tostring(epaisseur), window = "address:" .. adresse }))
end

local function pas(adresse, restant)
    if not actifs[adresse] then return end
    if restant <= 0 then
        actifs[adresse] = nil
        poser(adresse, "unset")
        return
    end
    -- restant impair = allumé, pair = éteint
    poser(adresse, (restant % 2 == 1) and (HYPR_COULEURS and HYPR_COULEURS.urgence or COULEUR) or "unset")
    hl.timer(function() pas(adresse, restant - 1) end, { timeout = DEMI_PERIODE, type = "oneshot" })
end

hl.on("window.urgent", function(w)
    local adresse = w and w.address
    if not adresse or actifs[adresse] then return end
    actifs[adresse] = true
    pas(adresse, CLIGNOTEMENTS * 2 - 1)
end)

-- Le focus arrive : on arrête tout de suite et on rend la bordure normale.
hl.on("window.active", function(w)
    local adresse = w and w.address
    if adresse and actifs[adresse] then
        actifs[adresse] = nil
        poser(adresse, "unset")
    end
end)
