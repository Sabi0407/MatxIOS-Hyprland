-- OMBRE QUI S'ADAPTE : plus légère quand la fenêtre active est tuilée, pleine (réglage de Réglages › Fenêtres) quand elle
-- flotte, pour donner une vraie profondeur aux cartes flottantes. Hyprland n'a qu'une ombre globale (pas de portée par
-- fenêtre) : le changement se fait donc à chaque changement de focus entre une fenêtre tuilée et une fenêtre flottante.
-- Les valeurs de départ sont relues dans la configuration : modifier l'ombre dans les Réglages reste respecté.

local RAPPORT_TUILEE = 0.7   -- portée de l'ombre d'une fenêtre tuilée = 70 % de la portée configurée

local base = hl.get_config("decoration.shadow.range")
if type(base) ~= "number" then return end

local etat = nil   -- "flottante" | "tuilee"

local function appliquer()
    local w = hl.get_active_window()
    local voulu = (w and w.floating) and "flottante" or "tuilee"
    if voulu == etat then return end
    etat = voulu
    local portee = (voulu == "flottante") and base or math.floor(base * RAPPORT_TUILEE + 0.5)
    hl.config({ decoration = { shadow = { range = portee } } })
end

hl.on("window.active", appliquer)
hl.on("window.update_state", appliquer)
appliquer()
