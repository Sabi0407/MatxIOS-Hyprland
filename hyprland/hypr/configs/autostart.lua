-- LANCEMENTS AUTOMATIQUES
-- Équivalent de exec-once : hl.on("hyprland.start") ne s'exécute qu'une fois au démarrage

hl.on("hyprland.start", function()

    -- Silence au démarrage : aucune notification (toast, son) tant que la demande de la YubiKey n'est pas passée.
    -- Le fichier est posé ici, avant l'île ; session-start.sh le retire après l'étape YubiKey (réussie, annulée ou sans clé).
    hl.exec_cmd("sh -c 'touch \"${XDG_RUNTIME_DIR:-/tmp}/boot-secrets.hold\"'")

    -- Systemd --user ne voit pas WAYLAND_DISPLAY tant qu'on ne le lui importe
    -- pas explicitement : sans ca, tout service --user avec
    -- ConditionEnvironment=WAYLAND_DISPLAY (hyprsunset.service par ex.) est
    -- silencieusement saute au demarrage ("start condition unmet"), sans
    -- jamais reessayer par la suite. D'ou hyprsunset qui ne s'activait plus
    -- apres un reboot meme avec le service enabled.
    hl.exec_cmd("systemctl --user import-environment WAYLAND_DISPLAY DISPLAY HYPRLAND_INSTANCE_SIGNATURE XDG_CURRENT_DESKTOP")
    -- Idem pour les services lancés par D-Bus (portail GTK) : sans l'affichage, xdg-desktop-portal-gtk sortait avec
    -- « cannot open display » au démarrage, le portail ne répondait plus et les applis GTK4/libadwaita (Delfin…) restaient
    -- sans fenêtre.
    hl.exec_cmd("dbus-update-activation-environment --systemd WAYLAND_DISPLAY DISPLAY HYPRLAND_INSTANCE_SIGNATURE XDG_CURRENT_DESKTOP")
    hl.exec_cmd("sh -c 'systemctl --user start hyprsunset.service 2>/dev/null; true'")

    -- Apparence et thème
    -- wallpaper.sh init lit l'etat reel du dernier fond choisi dans l'ile
    -- (~/.local/state/dynamique-island-wallpaper) et le reapplique correctement.
    hl.exec_cmd("sh -c 'sleep 1 && ~/.config/quickshell/dynamique-island/scripts/wallpaper.sh init'")
    hl.exec_cmd("~/.config/Scripts/system/appareils/apply-current-cursor.sh")
    -- Dynamique-island (shell Quickshell) : barre, notifications, lanceur, OSD.
    -- Le shell lancé est celui choisi dans Réglages › Shell (île par défaut) : shell-switch.sh start.
    hl.exec_cmd("~/.config/Scripts/system/ile/shell-switch.sh start")
    -- Caméra coupée par défaut à chaque session (F10 / Super+F10 la rallume).
    hl.exec_cmd("sudo -n /usr/sbin/modprobe -r uvcvideo")
    -- Presse-papiers de l'ile (Cliphist.qml) : l'ile detecte elle-meme les
    -- changements (wl-paste --watch echo x) mais ne stocke rien ; c'est ce
    -- watcher qui alimente la base cliphist que "cliphist list" relit (clip-store.sh
    -- = cliphist store + note de l'application source pour l'icône de l'historique).
    hl.exec_cmd("wl-paste --watch ~/.config/quickshell/dynamique-island/scripts/clip-store.sh")

    -- Secrets de l'ouverture de session, dans l'île, UNE demande à la fois et toujours dans cet ordre : trousseau (sans lui ProtonVPN et
    -- les secrets enregistrés restent bloqués), puis phrases des clés SSH du homelab, puis mot de passe Samba (partages, envois Jellysync).
    -- « Plus tard » sur une carte : plus de demande automatique pour cette étape pendant la session.
    hl.exec_cmd("~/.config/Scripts/system/homelab/session-start.sh")

    -- Services système
    hl.exec_cmd("~/.config/Scripts/system/alimentation/lid-switch-inhibit.sh")
    -- Bouton power physique : logind l'éteindrait aussitôt. On bloque son
    -- action (inhibiteur) et Hyprland (XF86PowerOff) ouvre à la place le menu
    -- d'alimentation du dynamic island.
    hl.exec_cmd("systemd-inhibit --what=handle-power-key --who=Hyprland --why='Bouton power gere par le dynamic island' --mode=block sleep infinity")
    hl.exec_cmd("hypridle -c ~/.config/hypr/hypridle.conf")
    -- Pas d'extinction d'écran ni de verrouillage automatique pendant un appel (micro actif).
    hl.exec_cmd("~/.config/Scripts/system/alimentation/inhibit-appel.sh")
    -- Réglages GTK pour les applis X11.
    hl.exec_cmd("sh -c 'command -v xsettingsd >/dev/null 2>&1 && xsettingsd'")

    -- Couleurs pywal des bordures : rien à lancer ici. look.lua charge runtime/pywal-colors.lua au démarrage, et
    -- palette-apply.sh le régénère à chaque changement de fond (la relance ici à chaque ouverture de session réécrivait
    -- le même fichier pendant le chargement de l'île, retirée le 25/12/2026).

    -- Bluetooth éteint au démarrage (BlueZ l'allume seul : AutoEnable=true
    -- par défaut). On réessaie le temps que le contrôleur soit prêt.
    hl.exec_cmd("sh -c 'for i in $(seq 1 20); do bluetoothctl power off 2>&1 | grep -q succeeded && break; sleep 1; done'")

    -- Applications
    -- Montage auto des clés/disques : thunar-volman (via le démon Thunar),
    -- qui ouvre aussi le volume dans Thunar. udiskie reste pour l'icône et les
    -- notifications, sans automount pour ne pas monter deux fois.
    hl.exec_cmd("thunar --daemon")
    hl.exec_cmd("/usr/sbin/udiskie --no-automount")
    -- Scratchpads préchargés cachés (Réglages › Scratchpad, scratchPreload
    -- dans flags.json ; Proton Pass seul depuis le 22/12/2026 : Signal caché coûtait ~3 % de CPU en continu).
    -- Proton Pass natif (AUR proton-pass-bin) : la version Flatpak ne pouvait
    -- pas écrire dans le presse-papier sous Hyprland.
    -- Lancés seulement une fois l'île prête (+ 3 s) : ces applis Electron saturent le processeur au démarrage,
    -- et l'île mettait alors beaucoup plus de temps à s'afficher.
    hl.exec_cmd("sh -c 'for i in $(seq 1 120); do qs -p ~/.config/quickshell/dynamique-island ipc show >/dev/null 2>&1 && break; sleep 0.5; done; sleep 3; ~/.config/Scripts/hypr/scratchpad-comms.sh preload'")

end)
