
-- RACCOURCIS CLAVIER

local vars        = require("configs.env")
local mainMod     = vars.mainMod
local terminal    = vars.terminal
local fileManager = vars.fileManager

-- Appels de l'île sans processus (22/12/2026) : dans ce fichier, une commande « qs -p …/dynamique-island ipc call
-- dynamique-island <fonction> <args> » devient un événement Hyprland « ile <fonction> <args> », reçu par shell.qml
-- (ipcEvent). Environ 25 ms et un processus de moins par appui. Les lignes de raccourcis restent écrites avec la commande
-- qs : la carte des raccourcis, Réglages › Raccourcis et Réglages › Son les lisent telles quelles.
-- Restent des processus : les commandes avec un secours (||) ou du shell (Super+S, Super+Alt+Suppr, Super+Ctrl+Espace),
-- et les cibles dock / son. Remis à l'original en fin de fichier. rawget : inactif dans le lecteur de raccourcis
-- (hypr-keybinds-data.sh), où hl.dsp.event n'existe pas.
local exec_cmd_original = hl.dsp.exec_cmd
if rawget(hl.dsp, "event") then
    local PREFIXE = "^qs %-p ~/%.config/quickshell/dynamique%-island ipc call dynamique%-island (.+)$"
    hl.dsp.exec_cmd = function(cmd)
        local reste = type(cmd) == "string" and cmd:match(PREFIXE)
        if reste and not reste:find("[|;&$`<>()]") then
            return hl.dsp.event("ile " .. reste)
        end
        return exec_cmd_original(cmd)
    end
end

-- ────────────────────────────────────────────────────────────────
-- Lancements rapides
-- ────────────────────────────────────────────────────────────────
hl.bind(mainMod .. " + RETURN",       hl.dsp.exec_cmd(terminal))
-- Thunar : ramène celui déjà ouvert au premier plan, centré (sinon en ouvre un)
hl.bind(mainMod .. " + E",            hl.dsp.exec_cmd("~/.config/Scripts/hypr/thunar-ici.sh"))
-- Nouveau Thunar placé à côté du précédent (les deux côte à côte, centrés)
hl.bind(mainMod .. " + ALT + E",      hl.dsp.exec_cmd("~/.config/Scripts/hypr/thunar-ici.sh --cote"))
-- Nouvelle fenêtre Thunar (même si une autre est déjà ouverte)
hl.bind(mainMod .. " + SHIFT + E",    hl.dsp.exec_cmd("thunar ~/Téléchargements"))
hl.bind(mainMod .. " + TAB",          hl.dsp.exec_cmd("qs -p ~/.config/quickshell/dynamique-island ipc call dynamique-island launcher \"\""))
-- Mode d'usage suivant (Normal, Travail, Film, Nuit) : un appui, un mode de plus, annoncé dans l'île.
hl.bind(mainMod .. " + ALT + N",       hl.dsp.exec_cmd("qs -p ~/.config/quickshell/dynamique-island ipc call dynamique-island modeNext"))
-- Mode présentation à la main (aussi automatique pendant un partage d'écran).
hl.bind(mainMod .. " + CTRL + P",        hl.dsp.exec_cmd("qs -p ~/.config/quickshell/dynamique-island ipc call dynamique-island presentation"))
hl.bind(mainMod .. " + W",            hl.dsp.exec_cmd("qs -p ~/.config/quickshell/dynamique-island ipc call dynamique-island wallpaper \"\""))
-- Super+Échap : 1 appui = menu Alimentation, 2 = verrouiller, 3 = mise en veille, 4 = redémarrer, 5 = éteindre (extinction propre après 5 s, compte à rebours dans l'île) (multi-tap.sh ; le bouton power fait pareil, voir XF86PowerOff plus bas).
hl.bind(mainMod .. " + ESCAPE",       hl.dsp.exec_cmd("~/.config/Scripts/system/ile/multi-tap.sh superesc"))
hl.bind(mainMod .. " + ALT + TAB",    hl.dsp.exec_cmd("~/.config/Scripts/hypr/scratchpad-comms.sh toggle proton-pass"))
-- Bascule vers la derniere fenêtre focus (toggle simple, pas un cycle).
hl.bind(mainMod .. " + CTRL + T",     hl.dsp.exec_cmd("~/.config/Scripts/hypr/focus-last.sh"))
-- Super+B : Firefox ; deux appuis : Brave Origin (multi-tap.sh)
hl.bind(mainMod .. " + B",            hl.dsp.exec_cmd("~/.config/Scripts/system/ile/multi-tap.sh superb"))
-- Super+Alt+B : Firefox privé ; deux appuis : Brave Tor
hl.bind(mainMod .. " + ALT + B",      hl.dsp.exec_cmd("~/.config/Scripts/system/ile/multi-tap.sh superaltb"))
hl.bind(mainMod .. " + O",            hl.dsp.exec_cmd("obsidian ~/Documents/Cours/"))
hl.bind(mainMod .. " + ALT + O",      hl.dsp.exec_cmd("obsidian ~/Documents/Perso/"))
-- Presse-papiers : dynamic island (remplace CopyQ).
hl.bind(mainMod .. " + C",            hl.dsp.exec_cmd("qs -p ~/.config/quickshell/dynamique-island ipc call dynamique-island clipboard \"\""))
-- Écrans : les fonctions viennent de configs/monitors.lua (appel direct de l'API Lua, aucun process lancé).
local monitors = require("configs.monitors")
-- Force le mode étendu (portable à gauche, MSI à droite).
hl.bind(mainMod .. " + ALT + R",          monitors.etendu, { description = "Mode étendu (portable à gauche, écran externe à droite)" })
-- Bascule mode étendu ↔ écran externe seul.
hl.bind(mainMod .. " + CTRL + SHIFT + M", monitors.basculer, { description = "Basculer mode étendu ↔ écran externe seul" })
hl.bind(mainMod .. " + K",            hl.dsp.exec_cmd("~/.config/Scripts/system/alimentation/auto-backlight.sh off"))
hl.bind(mainMod .. " + Z",            hl.dsp.exec_cmd("zathura"))
hl.bind(mainMod .. " + Q",            hl.dsp.exec_cmd("~/.config/Scripts/hypr/scratchpad-comms.sh toggle qbittorrent"))
-- Sort la fenêtre scratchpad active en mode normal ; ré-appui = retour scratchpad.
hl.bind(mainMod .. " + M",            hl.dsp.exec_cmd("~/.config/Scripts/hypr/scratchpad-comms.sh detach"))
-- Super+Maj+H : ouvre / ferme le panneau Homelab du dock du bas (services, état en ligne).
hl.bind(mainMod .. " + SHIFT + H",    hl.dsp.exec_cmd("qs -p ~/.config/quickshell/dynamique-island ipc call dock homelab"))
-- Dock au clavier : ←/→ ou Tab pour choisir, Entrée pour activer, Échap pour fermer (24/12/2026).
hl.bind(mainMod .. " + CTRL + D",     hl.dsp.exec_cmd("qs -p ~/.config/quickshell/dynamique-island ipc call dock clavier"))
-- Super+Alt+K : page de statut Uptime Kuma dans Firefox (secours par IP).
-- Recentre les fenêtres flottantes éparpillées sur le bureau courant.
hl.bind(mainMod .. " + SHIFT + D",    hl.dsp.exec_cmd("~/.config/Scripts/hypr/tidy-desktop.sh"))
-- Vide l'historique du presse-papiers de l'île (base cliphist).
-- Passe par l'île (vide l'historique + le contenu courant et notifie) ; sans île : cliphist directement + notification.
hl.bind(mainMod .. " + ALT + Delete", hl.dsp.exec_cmd("sh -c 'qs -p ~/.config/quickshell/dynamique-island ipc call dynamique-island clipboardWipe || notify-send -a Presse-papiers \"L île ne répond pas\" \"Rien n a été vidé.\"'"))

-- ────────────────────────────────────────────────────────────────
-- Fenêtres & layout
-- ────────────────────────────────────────────────────────────────
local long_f = false
-- Appui long (Hyprland ≥ 0.56, 24/12/2026) : Super+F maintenu ~0,6 s (délai de répétition du clavier) agrandit au lieu du plein
-- écran. Hyprland lancerait l'action normale ET l'appui long : la normale part donc au relâchement, et seulement si l'appui long
-- n'a pas agi. Super+X ferme de nouveau dès l'appui (25/12/2026, à sa demande : l'appui long ne lui convenait pas).
-- Super+X : fermer la fenêtre active.
hl.bind(mainMod .. " + X", hl.dsp.window.close())
-- Super+Maj+X : forcer la fermeture d'une appli figée (avant : Super+X maintenu).
hl.bind(mainMod .. " + SHIFT + X", hl.dsp.window.kill(), { description = "Forcer la fermeture d'une appli figée" })
-- Flottant : la fenêtre passe en 900×600 (taille de Signal) et se centre ; ré-appui = retour en tuilée.
hl.bind(mainMod .. " + V", function()
    local win = hl.get_active_window()
    if not win then return end
    local was_floating = win.floating
    hl.dispatch(hl.dsp.window.float({ action = "toggle" }))
    if not was_floating then
        -- Une fenêtre maximisée / plein écran refuse le redimensionnement : on sort de cet état d'abord.
        hl.dispatch(hl.dsp.window.fullscreen_state({ internal = 0, client = 0 }))
        hl.dispatch(hl.dsp.window.resize({ x = 900, y = 600, exact = true }))
        hl.dispatch(hl.dsp.window.center())
    end
end, { description = "Flottante 900×600 centrée ↔ tuilée" })
-- Super+F : plein écran ; maintenu : agrandir (la fenêtre garde la barre de l'île et les marges).
hl.bind(mainMod .. " + F", function() if long_f then long_f = false else hl.dispatch(hl.dsp.window.fullscreen({ mode = "fullscreen" })) end end, { release = true, description = "Plein écran" })
hl.bind(mainMod .. " + F", function() long_f = true; hl.dispatch(hl.dsp.window.fullscreen({ mode = "maximized" })) end, { long_press = true, description = "Agrandir sans plein écran" })
hl.bind(mainMod .. " + D", hl.dsp.exec_cmd("~/.config/Scripts/hypr/toggle_show_desktop.sh"))

-- Groupes / onglets
-- NB: os.execute("hyprctl dispatch X Y") est cassé en config Lua (l'argument
-- est réévalué comme du Lua) — on appelle l'API hl.dsp directement.
hl.bind(mainMod .. " + G",          hl.dsp.group.toggle())
hl.bind(mainMod .. " + SHIFT + G",  hl.dsp.group.lock({ action = "toggle" }))
-- Sortir une fenêtre d'un groupe ou l'y ajouter : Super+Maj+flèches (movewindoworgroup, plus bas). Les dispatchers
-- moveoutofgroup / moveintogroup n'existent pas dans l'API hl.dsp de ce build.
-- Super+Alt (et non Alt seul) : Alt+H/L restent libres pour les applis (mpv casque.lua).
hl.bind(mainMod .. " + ALT + H",    hl.dsp.exec_cmd("qs -p ~/.config/quickshell/dynamique-island ipc call dynamique-island page \"\" disques"))   -- carte Disques (3 disques du serveur en arc) ; ex group.prev
hl.bind(mainMod .. " + ALT + L",    hl.dsp.group.next())

-- Layout
hl.bind(mainMod .. " + P",            hl.dsp.exec_cmd("qs -p ~/.config/quickshell/dynamique-island ipc call son toggle"))   -- carte volume et luminosité (pavucontrol : lanceur)
-- Écrans : ouvre la petite carte des modes d'écran du dock (étendre, dupliquer, externe seul, portable seul, position, fréquence). Déplacer une fenêtre
-- sur l'autre écran : Super+Alt+flèches (elle passe d'un écran à l'autre au bord).
hl.bind(mainMod .. " + SHIFT + P",      hl.dsp.exec_cmd("qs -p ~/.config/quickshell/dynamique-island ipc call dock ecrans"))
-- Fusion vidéo : grande fenêtre de l'île (glisser des vidéos depuis Thunar)
hl.bind(mainMod .. " + ALT + F",      hl.dsp.exec_cmd("qs -p ~/.config/quickshell/dynamique-island ipc call dynamique-island videoMergeWindow"))
hl.bind(mainMod .. " + ALT + A",      hl.dsp.exec_cmd("qs -p ~/.config/quickshell/dynamique-island ipc call dynamique-island archiveWindow"))
hl.bind(mainMod .. " + ALT + W",      hl.dsp.exec_cmd("qs -p ~/.config/quickshell/dynamique-island ipc call dynamique-island renameSeries \"\""))
-- Fenêtre Git de l'île : état des dépôts, historique, synchroniser / annuler le dernier commit.
hl.bind(mainMod .. " + ALT + G",      hl.dsp.exec_cmd("qs -p ~/.config/quickshell/dynamique-island ipc call dynamique-island gitWindow"))
-- Réglages : fenêtre dédiée (ReglagesPanel.qml), façon impasto
hl.bind(mainMod .. " + ALT + S",      hl.dsp.exec_cmd("qs -p ~/.config/quickshell/dynamique-island ipc call dynamique-island settings"))
hl.bind(mainMod .. " + J",            hl.dsp.layout("togglesplit"))
hl.bind(mainMod .. " + ALT + RETURN", hl.dsp.layout("equalize"))
-- Super+Y : sélecteur de disposition du bureau dans l'île ; maintenu : retour à la disposition par défaut (cases égales).
-- L'action normale part au relâchement, et seulement si l'appui long n'a pas agi (comme Super+F).
local long_y = false
local choisir_disposition = hl.dsp.exec_cmd("qs -p ~/.config/quickshell/dynamique-island ipc call dynamique-island disposition \"\"")
local disposition_defaut  = hl.dsp.exec_cmd("~/.config/Scripts/hypr/toggle-layout.sh defaut")
hl.bind(mainMod .. " + Y", function() if long_y then long_y = false else hl.dispatch(choisir_disposition) end end, { release = true, description = "Choisir la disposition du bureau" })
hl.bind(mainMod .. " + Y", function() long_y = true; hl.dispatch(disposition_defaut) end, { long_press = true, description = "Disposition par défaut (cases égales)" })

-- Navigation clavier
hl.bind(mainMod .. " + left",  hl.dsp.focus({ direction = "left" }))
hl.bind(mainMod .. " + right", hl.dsp.focus({ direction = "right" }))
hl.bind(mainMod .. " + up",    hl.dsp.focus({ direction = "up" }))
hl.bind(mainMod .. " + down",  hl.dsp.focus({ direction = "down" }))

-- Déplacements (movewindoworgroup) — via API hl.dsp (exec hyprctl cassé en Lua)
hl.bind(mainMod .. " + SHIFT + left",  hl.dsp.group.move_window("l"))
hl.bind(mainMod .. " + SHIFT + right", hl.dsp.group.move_window("r"))
hl.bind(mainMod .. " + SHIFT + up",    hl.dsp.group.move_window("u"))
hl.bind(mainMod .. " + SHIFT + down",  hl.dsp.group.move_window("d"))

-- Déplacements (movewindow)
hl.bind(mainMod .. " + ALT + left",  hl.dsp.window.move({ direction = "left" }))
hl.bind(mainMod .. " + ALT + right", hl.dsp.window.move({ direction = "right" }))
hl.bind(mainMod .. " + ALT + up",    hl.dsp.window.move({ direction = "up" }))
hl.bind(mainMod .. " + ALT + down",  hl.dsp.window.move({ direction = "down" }))

-- Redimensionnement
hl.bind(mainMod .. " + CTRL + left",  hl.dsp.window.resize({ x = -50, y = 0,  relative = true }), { repeating = true })
hl.bind(mainMod .. " + CTRL + right", hl.dsp.window.resize({ x = 50,  y = 0,  relative = true }), { repeating = true })
hl.bind(mainMod .. " + CTRL + up",    hl.dsp.window.resize({ x = 0,   y = -50, relative = true }), { repeating = true })
hl.bind(mainMod .. " + CTRL + down",  hl.dsp.window.resize({ x = 0,   y = 50,  relative = true }), { repeating = true })
hl.bind(mainMod .. " + mouse:272",    hl.dsp.window.drag(),   { mouse = true })
hl.bind(mainMod .. " + mouse:273",    hl.dsp.window.resize(), { mouse = true })

-- ────────────────────────────────────────────────────────────────
-- Espaces de travail & scratchpad
-- ────────────────────────────────────────────────────────────────
hl.bind(mainMod .. " + I",         hl.dsp.workspace.toggle_special("special"))
hl.bind(mainMod .. " + SHIFT + I", hl.dsp.window.move({ workspace = "special" }))

-- Scratchpads apps dédiés (touches 1→3 et 5, keysyms AZERTY fr-oss)
hl.bind(mainMod .. " + ALT + ampersand",  hl.dsp.exec_cmd("~/.config/Scripts/hypr/scratchpad-comms.sh toggle spotify"))
hl.bind(mainMod .. " + ALT + eacute",     hl.dsp.exec_cmd("~/.config/Scripts/hypr/scratchpad-comms.sh toggle signal"))
hl.bind(mainMod .. " + ALT + quotedbl",   hl.dsp.exec_cmd("~/.config/Scripts/hypr/scratchpad-comms.sh toggle telegram"))
-- Anchor Notes : ouvre le site (les anciennes Notes rapides de l'île ont été supprimées le 14/11/2026).
-- ZapFast (WhatsApp) : touche 5. LocalSend et Terminal n'ont plus de raccourci (boutons du dock), Jellyfin non plus.
hl.bind(mainMod .. " + ALT + parenleft",  hl.dsp.exec_cmd("~/.config/Scripts/hypr/scratchpad-comms.sh toggle zapfast"))
-- Vidéo sur l'externe : la fenêtre active part en plein écran sur l'écran externe ; ré-appui = retour exact (bureau, position, taille).
hl.bind(mainMod .. " + SHIFT + F",        hl.dsp.exec_cmd("~/.config/Scripts/hypr/video-externe.sh"))
-- Débrancher l'écran externe proprement : passe en Portable seul puis prévient.
hl.bind(mainMod .. " + CTRL + SHIFT + D", hl.dsp.exec_cmd("qs -p ~/.config/quickshell/dynamique-island ipc call dynamique-island unplugScreen"))
hl.bind(mainMod .. " + ALT + V",          hl.dsp.exec_cmd("~/.config/Scripts/hypr/scratchpad-comms.sh toggle veracrypt"))
hl.bind(mainMod .. " + ALT + P",          hl.dsp.exec_cmd("qs -p ~/.config/quickshell/dynamique-island ipc call dynamique-island wifiCardView \"\" homepage"))
local LAISSER_PASSER = { pass_event = true }
-- Échap ferme le scratchpad focalisé. Implémenté en Lua natif (zéro process).
-- La touche est CONSOMMÉE quand elle ferme un scratchpad : avant (non_consuming), elle était aussi transmise à la
-- fenêtre qui reprenait le focus, d'où un programme interrompu ou un film sorti du plein écran.
-- Dans tous les autres cas, la vraie touche passe à qui a le clavier (retour { pass_event = true }). Avant le 24/12/2026 elle
-- était renvoyée par send_shortcut, et AVALÉE quand aucune fenêtre n'était active (bureau vide).
-- Les raccourcis Hyprland passent avant le focus clavier des calques : quand une carte de l'île (ou un autre calque) a le
-- clavier, Échap est pour elle, même si un scratchpad est la fenêtre active (avant, le scratchpad se fermait à sa place).
-- auto_consuming : si la fonction plante, Échap passe au lieu d'être avalé.
-- Filet : le scratchpad de terminal (kitty-scratch) ne se ferme jamais sur Échap (vim, un assistant en terminal…
-- s'en servent) ; il se ferme avec son raccourci.
hl.bind("Escape", function()
    for _, l in ipairs(hl.get_layers() or {}) do
        if l.mapped and (l.keyboard_interactivity or 0) ~= 0 then return LAISSER_PASSER end
    end

    local win = hl.get_active_window()
    if not win then return LAISSER_PASSER end

    local ws = win.workspace
    local cls = win.class or ""
    if ws and ws.special and not cls:match("^kitty") then
        -- ws.name vaut "special:signal" ; toggle_special attend "signal".
        hl.dispatch(hl.dsp.workspace.toggle_special((ws.name:gsub("^special:", ""))))
        return
    end

    -- Appli sortie avec son Thunar côte à côte (étiquette posée par scratchpad-comms.sh cote) : les deux rentrent
    -- ensemble dans le scratchpad, Thunar compris.
    local tags = type(win.tags) == "table" and win.tags or { win.tags }
    for _, t in ipairs(tags) do
        if t == "scratchpaire" then
            hl.exec_cmd("~/.config/Scripts/hypr/scratchpad-comms.sh ranger " .. win.address)
            return
        end
    end

    return LAISSER_PASSER
end, { auto_consuming = true, description = "Masquer le scratchpad affiché (sinon Échap passe à l'appli)" })

-- Accès direct workspaces par keysym (hl.bind ne supporte pas code:XX :
-- il enregistre un bind à touche vide qui attrape n'importe quelle touche).
-- AZERTY fr-oss : rangée chiffres = & é " ' ( - è _ ç à. Hyprland matche
-- toujours le keysym de base, Shift ou pas (SHIFT + eacute = mod+shift+2).
local wsKeys = { "ampersand", "eacute", "quotedbl", "apostrophe", "parenleft",
                 "minus", "egrave", "underscore", "ccedilla", "agrave" }
for i = 1, 10 do
    local ws = i  -- copie locale pour la closure
    hl.bind(mainMod .. " + " .. wsKeys[i],
        hl.dsp.focus({ workspace = ws }))
    -- Déplace la fenêtre active vers le workspace (le focus suit).
    -- NB: passer par exec "hyprctl dispatch ..." est cassé ici — en config
    -- Lua, hyprctl réévalue l'argument comme du Lua. On appelle donc l'API
    -- hl.dsp directement. SHIFT + keysym de base : SHIFT+quotedbl = shift+3.
    hl.bind(mainMod .. " + SHIFT + " .. wsKeys[i],
        hl.dsp.window.move({ workspace = ws }))
end

-- Défilement workspaces
hl.bind(mainMod .. " + SHIFT + mouse_down", hl.dsp.focus({ workspace = "e+1" }))
hl.bind(mainMod .. " + SHIFT + mouse_up",   hl.dsp.focus({ workspace = "e-1" }))

-- ────────────────────────────────────────────────────────────────
-- Session & scripts
-- ────────────────────────────────────────────────────────────────
hl.bind(mainMod .. " + CTRL + SHIFT + Q", hl.dsp.exit())
hl.bind("SUPER + L",                      hl.dsp.exec_cmd("~/.config/Scripts/system/verrouillage/lock-start.sh"))
-- Rouvre la dernière fenêtre fermée (fenêtre normale ou app de scratchpad : la plus récente des deux).
hl.bind(mainMod .. " + SHIFT + T",        hl.dsp.exec_cmd("~/.config/Scripts/hypr/scratchpad-comms.sh restore"))
-- Remet la veille en marche (ancien Super+Maj+T).
hl.bind(mainMod .. " + CTRL + SHIFT + T", hl.dsp.exec_cmd("~/.config/Scripts/system/alimentation/toggle-sleep-inhibit.sh --force-off"))
-- SOS affichage : écran noir / luminosité à 0 / écrans éteints, réparé en un geste (toast du résultat).
hl.bind(mainMod .. " + CTRL + ESCAPE",  hl.dsp.exec_cmd("~/.config/Scripts/system/alimentation/sos-affichage.sh"))
-- Vesktop : focalise la fenêtre existante, sinon le lance.
hl.bind(mainMod .. " + ALT + T",          hl.dsp.exec_cmd("~/.config/Scripts/hypr/lancer-ou-focus.sh '^vesktop$' vesktop"))
-- VSCodium : idem.
hl.bind(mainMod .. " + ALT + C",          hl.dsp.exec_cmd("~/.config/Scripts/hypr/lancer-ou-focus.sh '^(codium|vscodium)$' codium"))
hl.bind(mainMod .. " + CTRL + R",         hl.dsp.exec_cmd("~/.config/Scripts/hypr/reload-all.sh"))
hl.bind(mainMod .. " + CTRL + SHIFT + R", hl.dsp.exec_cmd("~/.config/Scripts/system/ile/restart-island.sh"))
-- Super+N : bloc Notifications seul (IPC notifCenter), dans tous les styles d'île.
hl.bind(mainMod .. " + N",               hl.dsp.exec_cmd("qs -p ~/.config/quickshell/dynamique-island ipc call dynamique-island notifCenter \"\""))
-- Dernière notification : l'ouvrir (Shift) ou l'effacer (Ctrl).
hl.bind(mainMod .. " + SHIFT + N",       hl.dsp.exec_cmd("qs -p ~/.config/quickshell/dynamique-island ipc call dynamique-island notifOpen"))
hl.bind(mainMod .. " + CTRL + N",        hl.dsp.exec_cmd("qs -p ~/.config/quickshell/dynamique-island ipc call dynamique-island notifDismiss"))
-- Basculement du capot : Super+Alt+Maj+R (Super+R = redimensionner, Super+Alt+R = mode étendu).
hl.bind(mainMod .. " + ALT + SHIFT + R",  hl.dsp.exec_cmd("~/.config/Scripts/hypr/gestion-capot-ecrans.sh toggle"))
hl.bind(mainMod .. " + CTRL + E",         hl.dsp.exec_cmd("~/.config/Scripts/hypr/espace-travail-hyprland.sh"))

-- L'écran actif vient de Hyprland lui-même (Lua natif, 24/12/2026 ; avant : sh + hyprctl + jq à chaque appui).
local function peek_ecran_actif()
    local m = hl.get_active_monitor()
    hl.dispatch(hl.dsp.event('ile peek "' .. ((m and m.name) or "") .. '"'))
end
-- Super+Ctrl+Espace : l'île avec l'heure et la date sur l'écran actif (elle se referme seule ; un second appui la ferme).
hl.bind(mainMod .. " + CTRL + SPACE",     peek_ecran_actif, { description = "Heure et date dans l'île (écran actif)" })
-- Vue d'ensemble des fenêtres par bureau (WorkspaceOverview.qml).
hl.bind(mainMod .. " + ALT + SPACE",      hl.dsp.exec_cmd("qs -p ~/.config/quickshell/dynamique-island ipc call dynamique-island overview \"\""))
-- Alt+Tab : sélecteur de fenêtres par récence (lanceur de l'île en mode fenêtres). Un appui bref = retour à la fenêtre précédente ;
-- Tab répété = fenêtres suivantes, Alt+Maj+Tab = en arrière, relâcher Alt = valider, Échap = annuler.
hl.bind("ALT + TAB",                      hl.dsp.exec_cmd("qs -p ~/.config/quickshell/dynamique-island ipc call dynamique-island windows \"\" 1"))
hl.bind("ALT + SHIFT + TAB",              hl.dsp.exec_cmd("qs -p ~/.config/quickshell/dynamique-island ipc call dynamique-island windows \"\" -1"))
-- Alt+Espace : même vue d'ensemble (raccourci court façon Windows).
hl.bind("ALT + SPACE",                    hl.dsp.exec_cmd("qs -p ~/.config/quickshell/dynamique-island ipc call dynamique-island overview \"\""))

-- Gestion capot laptop (locked = actif même sur écran de verrouillage)
hl.bind("switch:on:Lid Switch",  hl.dsp.exec_cmd("~/.config/Scripts/hypr/gestion-capot-ecrans.sh fermer"), { locked = true })
hl.bind("switch:off:Lid Switch", hl.dsp.exec_cmd("~/.config/Scripts/hypr/gestion-capot-ecrans.sh ouvrir"), { locked = true })

-- ────────────────────────────────────────────────────────────────
-- Captures & enregistrements
-- ────────────────────────────────────────────────────────────────
-- Super+S : avec un écran externe, l'île demande d'abord Écran du PC / Écran externe / Zone (second Super+S = zone) ;
-- sinon, sélecteur Zone / Fenêtre / Écran / Texte (écran figé) directement. L'aperçu s'ouvre ensuite dans l'île
-- (Copier, Annoter, Flouter, Texte, Épingler, Supprimer). Les autres raccourcis de capture (Print, Maj/Alt/Ctrl+Alt+Print,
-- minuteurs Super+Ctrl(+Maj)+S, enregistrement Super+Print) ont été retirés le 05/12/2026 avec la page Réglages › Captures.
-- « || » : l'île arrêtée, l'outil de capture s'ouvre quand même.
hl.bind(mainMod .. " + S",          hl.dsp.exec_cmd("qs -p ~/.config/quickshell/dynamique-island ipc call dynamique-island quickShot \"\" || ~/.config/Scripts/system/ile/hyprquickshot-launch.sh"))

-- ────────────────────────────────────────────────────────────────
-- Snap fenêtre (CTRL+SHIFT+Arrow)
-- ────────────────────────────────────────────────────────────────
hl.bind(mainMod .. " + CTRL + SHIFT + left",  hl.dsp.exec_cmd("~/.config/Scripts/hypr/snap-window.sh left"))
hl.bind(mainMod .. " + CTRL + SHIFT + right", hl.dsp.exec_cmd("~/.config/Scripts/hypr/snap-window.sh right"))
hl.bind(mainMod .. " + CTRL + SHIFT + up",    hl.dsp.exec_cmd("~/.config/Scripts/hypr/snap-window.sh up"))
hl.bind(mainMod .. " + CTRL + SHIFT + down",  hl.dsp.exec_cmd("~/.config/Scripts/hypr/snap-window.sh down"))

-- ────────────────────────────────────────────────────────────────
-- Apparence & backups
-- ────────────────────────────────────────────────────────────────
hl.bind(mainMod .. " + ALT + SHIFT + W",   hl.dsp.exec_cmd("qs -p ~/.config/quickshell/dynamique-island ipc call dynamique-island page \"\" appearance"))
hl.bind(mainMod .. " + SHIFT + O", hl.dsp.exec_cmd("~/.config/Scripts/system/sauvegarde/backup-usb.sh"))
-- Verre liquide : variante de flou suivante / précédente (givre, nacré, prisme, onde au clic, eau, aurore, pluie…), retenue
-- pour le verre liquide ; Super+Ctrl+Z annule (flou-variante.sh, 24/12/2026).
hl.bind(mainMod .. " + CTRL + B",          hl.dsp.exec_cmd("~/.config/Scripts/hypr/flou-variante.sh suivante"))
hl.bind(mainMod .. " + CTRL + SHIFT + B",  hl.dsp.exec_cmd("~/.config/Scripts/hypr/flou-variante.sh precedente"))

-- ────────────────────────────────────────────────────────────────
-- Audio & luminosité
-- (pas de séparateur de fermeture ici : la carte des raccourcis prendrait le commentaire suivant pour un titre de section)

-- Bouton power physique : menu d'alimentation (voir autostart.lua pour logind).
-- Bouton power (appui+relâchement simultanés sur ce PC) : 1 appui = menu Alimentation, 2 = verrouiller, 3 = veille,
-- 4 = redémarrer, 5 = éteindre après 5 s (compte à rebours dans l'île) (voir multi-tap.sh).
hl.bind("XF86PowerOff", hl.dsp.exec_cmd("~/.config/Scripts/system/ile/multi-tap.sh superesc"), { locked = true })
hl.bind("XF86AudioRaiseVolume",  hl.dsp.exec_cmd("wpctl set-volume -l 1.0 @DEFAULT_AUDIO_SINK@ 5%+"),          { locked = true, repeating = true })
hl.bind("XF86AudioLowerVolume",  hl.dsp.exec_cmd("wpctl set-volume @DEFAULT_AUDIO_SINK@ 5%-"),          { locked = true, repeating = true })
hl.bind("XF86AudioMute",         hl.dsp.exec_cmd("~/.config/Scripts/system/appareils/toggle_output_mute.sh"), { locked = true })
hl.bind("XF86AudioMicMute",      hl.dsp.exec_cmd("wpctl set-mute @DEFAULT_AUDIO_SOURCE@ toggle"),  { locked = true })
hl.bind("XF86MonBrightnessUp",   hl.dsp.exec_cmd("~/.config/Scripts/system/alimentation/luminosite-ecran.sh up"),             { locked = true, repeating = true })
hl.bind("XF86MonBrightnessDown", hl.dsp.exec_cmd("~/.config/Scripts/system/alimentation/luminosite-ecran.sh down"),             { locked = true, repeating = true })
-- Même schéma que les touches multimédia physiques, accessible avec Super :
-- F1 muet · F2/F3 volume −/+ · F4/F5 luminosité −/+ · F6 pavé tactile ·
-- F7 rétroéclairage clavier · F9 micro · F10 caméra · F11 style Material ↔ Glass.
hl.bind(mainMod .. " + F1",      hl.dsp.exec_cmd("~/.config/Scripts/system/appareils/toggle_output_mute.sh"), { locked = true })
hl.bind(mainMod .. " + F2",      hl.dsp.exec_cmd("wpctl set-volume @DEFAULT_AUDIO_SINK@ 5%-"),          { locked = true, repeating = true })
hl.bind(mainMod .. " + F3",      hl.dsp.exec_cmd("wpctl set-volume -l 1.0 @DEFAULT_AUDIO_SINK@ 5%+"),          { locked = true, repeating = true })
hl.bind(mainMod .. " + F4",      hl.dsp.exec_cmd("~/.config/Scripts/system/alimentation/luminosite-ecran.sh down"),             { locked = true, repeating = true })
hl.bind(mainMod .. " + F5",      hl.dsp.exec_cmd("~/.config/Scripts/system/alimentation/luminosite-ecran.sh up"),             { locked = true, repeating = true })
hl.bind(mainMod .. " + F6",      hl.dsp.exec_cmd("~/.config/Scripts/system/appareils/toggle-touchpad.sh"), { locked = true })
-- Liste des raccourcis clavier (carte au centre de l'île) ; ré-appui = fermer.
hl.bind(mainMod .. " + ALT + X",   hl.dsp.exec_cmd("qs -p ~/.config/quickshell/dynamique-island ipc call dynamique-island page \"\" raccourcis"))
-- Calendrier (D comme date) et moniteur système (M) au centre de l'île ; ré-appui = fermer.
hl.bind(mainMod .. " + ALT + D",   hl.dsp.exec_cmd("qs -p ~/.config/quickshell/dynamique-island ipc call dynamique-island calendar \"\""))
hl.bind(mainMod .. " + ALT + M",   hl.dsp.exec_cmd("qs -p ~/.config/quickshell/dynamique-island ipc call dynamique-island sysmon \"\""))
-- Bascule Material ↔ Glass (notification + régénération des styles).
hl.bind(mainMod .. " + F11",     hl.dsp.exec_cmd("qs -p ~/.config/quickshell/dynamique-island ipc call dynamique-island toggleStyle"), { locked = true })
hl.bind(mainMod .. " + F7",      hl.dsp.exec_cmd("~/.config/Scripts/system/alimentation/auto-backlight.sh cycle"), { locked = true })
hl.bind(mainMod .. " + F9",      hl.dsp.exec_cmd("wpctl set-mute @DEFAULT_AUDIO_SOURCE@ toggle"),  { locked = true })
hl.bind(mainMod .. " + F10",     hl.dsp.exec_cmd("~/.config/Scripts/system/appareils/toggle-camera.sh"), { locked = true })
hl.bind("XF86AudioNext",         hl.dsp.exec_cmd("playerctl next"),        { locked = true })
-- Neutralise les événements play/pause parasites envoyés avec certaines touches volume (no_op : aucun processus lancé).
hl.bind("XF86AudioPause",        hl.dsp.no_op(),  { locked = true })
hl.bind("XF86AudioPlay",         hl.dsp.no_op(),  { locked = true })
hl.bind("XF86AudioPrev",         hl.dsp.exec_cmd("playerctl previous"),    { locked = true })
hl.bind("XF86KbdBrightnessUp",   hl.dsp.exec_cmd("~/.config/Scripts/system/alimentation/auto-backlight.sh up"),    { locked = true, repeating = true })
hl.bind("XF86KbdBrightnessDown", hl.dsp.exec_cmd("~/.config/Scripts/system/alimentation/auto-backlight.sh down"),  { locked = true, repeating = true })
hl.bind("XF86KbdLightOnOff",     hl.dsp.exec_cmd("~/.config/Scripts/system/alimentation/auto-backlight.sh cycle"), { locked = true })

-- Touches F1-F12 nues : plus aucun bind global. Elles allaient avant faire
-- volume/luminosité/etc. EN PLUS d'être transmises aux applis (« fallback
-- FnLock »), ce qui parasitait F5 (actualiser), F3 (suivant), F10... Volume,
-- luminosité et micro passent par les touches multimédia (Fn+Fx, codes
-- XF86Audio*/XF86MonBrightness* liés plus haut), et Super+F1 à F10
-- restent disponibles au clavier.
-- Touche caméra (F10) : active/désactive la caméra.
hl.bind("XF86WebCam", hl.dsp.exec_cmd("~/.config/Scripts/system/appareils/toggle-camera.sh"), { locked = true })
hl.bind("XF86TouchpadToggle",     hl.dsp.exec_cmd("~/.config/Scripts/system/appareils/toggle-touchpad.sh"), { locked = true })

-- Verr Maj / Verr Num : non_consuming pour laisser la touche faire son
-- travail normal (le kernel bascule la LED tout seul), le bind ne sert qu'à
-- déclencher l'OSD Quickshell (voir lock-osd.sh — Hyprland n'émet aucun
-- évènement pour ces deux LED, contrairement à la plupart des autres états).
-- locked = true : l'OSD doit rester utile même sur l'écran de verrouillage.
-- ignore_mods = true : depuis Hyprland 0.57, Caps_Lock et Num_Lock comptent
-- comme modificateurs (CAPS / MOD2) ; à l'appui, Hyprland ajoute ce
-- modificateur à l'état courant, donc un bind sans modificateur ne
-- correspond jamais et l'OSD ne s'affichait plus.
hl.bind("Caps_Lock", hl.dsp.exec_cmd("~/.config/Scripts/system/verrouillage/lock-osd.sh capslock"), { locked = true, non_consuming = true, ignore_mods = true })
hl.bind("Num_Lock",  hl.dsp.exec_cmd("~/.config/Scripts/system/verrouillage/lock-osd.sh numlock"),  { locked = true, non_consuming = true, ignore_mods = true })
-- Fn Lock (Fn+Échap, ASUS) : le firmware bascule seul, on ne fait qu'afficher l'OSD.
hl.bind("XF86Fn_Esc", hl.dsp.exec_cmd("~/.config/Scripts/system/verrouillage/lock-osd.sh fnlock"), { locked = true, non_consuming = true })

-- ────────────────────────────────────────────────────────────────
-- Zoom curseur
-- Lua natif (24/12/2026) : avant, chaque cran lançait sh + hyprctl getoption + awk + hyprctl eval (3 à 4 processus,
-- environ 25 par seconde en maintenant la touche). Le facteur ne descend jamais sous 1 (1 = pas de zoom).
-- ────────────────────────────────────────────────────────────────
local function zoomer(facteur)
    return function()
        local z = tonumber((hl.get_config("cursor.zoom_factor"))) or 1
        hl.config({ cursor = { zoom_factor = math.max(1.0, z * facteur) } })
    end
end
local zoomIn, zoomOut = zoomer(1.1), zoomer(0.9)
local function zoomReset() hl.config({ cursor = { zoom_factor = 1.0 } }) end

-- Zoom avant
hl.bind(mainMod .. " + equal",            zoomIn,    { repeating = true, description = "Zoom avant" })
hl.bind(mainMod .. " + KP_ADD",           zoomIn,    { repeating = true, description = "Zoom avant" })
-- Zoom arrière
hl.bind(mainMod .. " + parenright",       zoomOut,   { repeating = true, description = "Zoom arrière" })
hl.bind(mainMod .. " + KP_SUBTRACT",      zoomOut,   { repeating = true, description = "Zoom arrière" })
-- Zoom à la molette (avant / arrière)
hl.bind(mainMod .. " + CTRL + ALT + mouse_down", zoomIn,  { description = "Zoom avant (molette)" })
hl.bind(mainMod .. " + CTRL + ALT + mouse_up",   zoomOut, { description = "Zoom arrière (molette)" })
-- Zoom normal (aucun grossissement)
hl.bind(mainMod .. " + SHIFT + equal",       zoomReset, { description = "Zoom normal" })

-- ────────────────────────────────────────────────────────────────
-- Fenêtres, bureaux et modes à touches
-- Disposition monocle (une fenêtre à la fois, Super+Y) : cycle_next n'y fait rien, on passe par le message de la disposition.
local function fenetre_voisine(suivante)
    return function()
        local ws = hl.get_active_workspace()
        if ws and ws.tiled_layout == "monocle" then
            hl.dispatch(hl.dsp.layout(suivante and "cyclenext" or "cycleprev"))
        else
            hl.dispatch(hl.dsp.window.cycle_next({ next = suivante }))
        end
    end
end
-- Fenêtre suivante / précédente DU BUREAU COURANT (Alt+Tab, lui, suit la récence sur tous les bureaux).
hl.bind(mainMod .. " + U",              fenetre_voisine(true),  { description = "Fenêtre suivante du bureau" })
-- Fenêtre précédente du bureau courant.
hl.bind(mainMod .. " + SHIFT + U",      fenetre_voisine(false), { description = "Fenêtre précédente du bureau" })
-- Envoie la fenêtre active au bureau suivant SANS la suivre (pour trier pendant qu'on travaille).
hl.bind(mainMod .. " + ALT + SHIFT + right", hl.dsp.window.move({ workspace = "r+1", follow = false }))
-- Envoie la fenêtre active au bureau précédent SANS la suivre.
hl.bind(mainMod .. " + ALT + SHIFT + left",  hl.dsp.window.move({ workspace = "r-1", follow = false }))
-- Échange les bureaux affichés sur l'écran du portable et sur l'écran externe.
hl.bind(mainMod .. " + SHIFT + TAB", function()
    -- Les deux écrans doivent être allumés et sans miroir : en « externe seul », l'écran du portable existe encore mais il est
    -- éteint (avant le 24/12/2026, l'échange était tenté quand même).
    local a, b = hl.get_monitor("eDP-1"), hl.get_monitor("HDMI-A-1")
    if a and b and a.enabled ~= false and b.enabled ~= false and not a.is_mirror and not b.is_mirror then
        hl.dispatch(hl.dsp.workspace.swap_monitors({ monitor1 = "eDP-1", monitor2 = "HDMI-A-1" }))
    else
        hl.notification.create({ text = "Il faut les deux écrans allumés côte à côte (mode étendu) pour échanger leurs bureaux", timeout = 2500, icon = 1 })
    end
end, { description = "Échanger les bureaux des deux écrans" })
-- Annule le dernier réglage fait dans Réglages › Fenêtres ; un second appui le rétablit.
hl.bind(mainMod .. " + CTRL + Z",       hl.dsp.exec_cmd("~/.config/Scripts/hypr/hypr-annuler.sh"))
-- Colonne plus étroite en scrolling (1/3, 1/2, 2/3, pleine largeur) ou fenêtre maître plus étroite en master.
hl.bind(mainMod .. " + comma", function()
    local ws = hl.get_active_workspace()
    local mode = ws and ws.tiled_layout
    if mode == "scrolling" then hl.dispatch(hl.dsp.layout("colresize -conf"))
    elseif mode == "master" then hl.dispatch(hl.dsp.layout("mfact -0.05")) end
end, { repeating = true, description = "Colonne ou fenêtre maître plus étroite" })
-- Colonne plus large en scrolling ou fenêtre maître plus large en master.
hl.bind(mainMod .. " + semicolon", function()
    local ws = hl.get_active_workspace()
    local mode = ws and ws.tiled_layout
    if mode == "scrolling" then hl.dispatch(hl.dsp.layout("colresize +conf"))
    elseif mode == "master" then hl.dispatch(hl.dsp.layout("mfact +0.05")) end
end, { repeating = true, description = "Colonne ou fenêtre maître plus large" })

local modes = require("configs.submaps")
-- Redimensionner la fenêtre active avec les flèches (Maj = pas fin, Échap = terminer).
hl.bind(mainMod .. " + R",              modes.redimension,  { description = "Mode redimensionner (flèches ; Maj = pas fin)" })
-- Volume (haut/bas), luminosité (gauche/droite) et muet (M) au clavier.
hl.bind(mainMod .. " + CTRL + V",       modes.reglages_son, { description = "Mode volume et luminosité au clavier" })
-- Mémoriser la fenêtre active : Super+Maj+A puis une lettre.
hl.bind(mainMod .. " + SHIFT + A",      modes.marque_poser, { description = "Mémoriser la fenêtre active (puis une lettre)" })
-- Revenir à une fenêtre mémorisée : Super+A puis sa lettre.
hl.bind(mainMod .. " + A",              modes.marque_aller, { description = "Revenir à une fenêtre mémorisée (puis sa lettre)" })
-- Lanceur par lettre : F Firefox, B Brave, T Thunar, C VSCodium, K terminal, O Obsidian, D Vesktop, Z Zathura, S Spotify, G Signal.
hl.bind(mainMod .. " + SHIFT + RETURN", modes.lanceur,      { description = "Lanceur par lettre (F Firefox, B Brave, T Thunar…)" })
-- Mode concentration : notifications coupées, fenêtres autour assombries ; second appui = retour.
hl.bind(mainMod .. " + CTRL + F",       require("configs.concentration"), { description = "Mode concentration" })

-- Raccourcis multi-appuis ajoutés depuis Réglages
pcall(require, "configs.runtime.custom-taps")

-- Fin des appels de l'île sans processus (voir en haut du fichier).
hl.dsp.exec_cmd = exec_cmd_original


