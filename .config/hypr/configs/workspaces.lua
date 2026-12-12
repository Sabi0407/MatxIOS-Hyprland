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
