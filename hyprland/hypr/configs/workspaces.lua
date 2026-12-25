-- WORKSPACES ET ÉCRANS
-- Mode étendu : 1-5 écran interne (eDP-1), 6-10 écran externe (HDMI-A-1)
-- Mode externe seul : ces règles sont ignorées (eDP-1 désactivé)

-- Laptop (eDP-1) : workspaces 1-5
hl.workspace_rule({ workspace = 1, monitor = "eDP-1", default = true })
hl.workspace_rule({ workspace = 2, monitor = "eDP-1" })
hl.workspace_rule({ workspace = 3, monitor = "eDP-1" })
hl.workspace_rule({ workspace = 4, monitor = "eDP-1" })
hl.workspace_rule({ workspace = 5, monitor = "eDP-1" })

-- MSI (HDMI-A-1) : workspaces 6-10
hl.workspace_rule({ workspace = 6,  monitor = "HDMI-A-1", default = true })
hl.workspace_rule({ workspace = 7,  monitor = "HDMI-A-1" })
hl.workspace_rule({ workspace = 8,  monitor = "HDMI-A-1" })
hl.workspace_rule({ workspace = 9,  monitor = "HDMI-A-1" })
hl.workspace_rule({ workspace = 10, monitor = "HDMI-A-1" })

-- Une seule fenêtre (tuilée) sur le bureau : marges extérieures réduites (10 → 6 px) pour gagner de la place.
-- Les marges intérieures n'ont pas d'effet avec une fenêtre seule.
hl.workspace_rule({ workspace = "w[tv1]", gaps_out = 6 })

-- Disposition propre à chaque bureau (dwindle / master / scrolling / monocle / lua:grille de dispositions.lua), choisie avec
-- Super+Y et mémorisée par toggle-layout.sh.
-- Un bureau absent du fichier garde la disposition générale (look.lua).
do
    local f = io.open((os.getenv("HOME") or "") .. "/.config/hypr/configs/runtime/layouts-bureaux.tsv", "r")
    if f then
        for ligne in f:lines() do
            local n, l = ligne:match("^(%d+)\t([%a:]+)$")
            if n and (l == "dwindle" or l == "master" or l == "scrolling" or l == "monocle" or l == "lua:grille") then
                hl.workspace_rule({ workspace = tonumber(n), layout = l })
            end
        end
        f:close()
    end
end
