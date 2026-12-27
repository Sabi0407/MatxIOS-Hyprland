// Commandes de l'île appelées de l'extérieur : `qs -p ~/.config/quickshell/dynamique-island ipc call dynamique-island <commande> …`
// (raccourcis Hyprland, scripts, Thunar, lanceur). Sorti de shell.qml le 23/12/2026 ; `shell` = la racine de shell.qml (ShellRoot),
// dont les fonctions et propriétés étaient appelées `root.` ici. shell.qml appelle aussi ces fonctions en interne (ipcEvent).
// Une seule IpcHandler par cible : toutes les commandes de « dynamique-island » restent donc dans ce fichier.
import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Hyprland
import "../Singletons"

// Racine = Scope et non IpcHandler : une propriété posée sur l'IpcHandler serait exposée en IPC (avertissement
// « Type QVariant cannot be used across IPC »). `handler` sert à shell.qml (ipcEvent) pour appeler ces fonctions en interne.
Scope {
    id: ipcScope
    /** Racine de shell.qml. */
    property var shell
    readonly property alias handler: ileIpc
    // Appels internes de l'île sans processus qs (Singletons/IleBus.qml).
    Component.onCompleted: IleBus.handler = ileIpc

    IpcHandler {
        id: ileIpc
        target: "dynamique-island"
        function calendar(mon: string): void { shell.toggleSurface(mon, "calendar"); }
        /** Aperçu de l'animation de changement d'écran : `ipc call dynamique-island displayFx etendu|externe-seul|interne-seul|plug|unplug`. */
        function displayFx(kind: string): void { Displays.fx(kind, "Écran de démonstration"); }
        /** Essai du zoom / dézoom de l'écran externe seul : `ipc call dynamique-island screenZoom`. */
        function screenZoom(): void { Displays.fx("etendu", "Écran de démonstration"); }
        /** Passe en Portable seul et prévient qu'on peut débrancher l'écran externe (bouton du dock, Super+Ctrl+Maj+D). */
        function unplugScreen(): void { Displays.unplugSafe(); }
        /** Fenêtre Git (Mod+Alt+G, clic sur la bulle GitHub). */
        function gitWindow(): void { shell.gitWinOpen = !shell.gitWinOpen; }
        /** Essaie un style de l'île 8 s : `… tryFace dynamicv2|minimal|stripmin`. */
        function tryFace(face: string): void { Preview.tryFace(face); }
        /** Ouvre (sans jamais fermer) la fenêtre « Mises à jour en direct » : bouton « Voir le détail » des notifications de fin de mise à jour. */
        function updateLiveOpen(tab: string): void { Updates.openLive(tab, ""); }
        /** Fenêtre « Réglages » (Super+Alt+S), façon impasto. */
        function settings(): void { shell.reglagesPage = ""; shell.reglagesOpen = !shell.reglagesOpen; }
        /** Ouvre la fenêtre Réglages sur une page (apparence, systeme, raccourcis, sauvegarde). */
        function settingsPage(page: string): void { shell.openReglages(page); }
        /** Visualiseur d'image au centre de l'écran (presse-papier › Prévisualiser) : `imageView <fichier> <écran>`. */
        function imageView(path: string, mon: string): void { shell.viewMon = mon; shell.viewPath = path; shell.viewOpen = path.length > 0; }
        function launcher(mon: string): void { shell.toggleSurface(mon, "launcher"); }
        /** Alt+Tab : sélecteur de fenêtres par récence (lanceur en mode « @ »). dir = 1 suivante, -1 précédente ;
         *  un nouvel appel pendant qu'il est ouvert fait avancer la sélection, relâcher Alt valide. */
        function windows(mon: string, dir: int): void { shell.openSwitcher(mon, dir); }
        function power(mon: string): void { shell.toggleSurface(mon, "power"); }
        /** Super+Y : sélecteur de disposition des fenêtres ; déjà ouvert, Super+Y avance d'une case. */
        function disposition(mon: string): void {
            if (shell.openSurface === "disposition") Dispositions.move(1);
            else shell.toggleSurface(mon, "disposition");
        }
        function wifiCard(mon: string): void { shell.toggleWifiCard(mon); }
        function overview(mon: string): void { shell.toggleOverview(mon); }
        function wifiCardView(mon: string, view: string): void { shell.openWifiCardView(mon, view); }
        /** Propose d'envoyer ces vidéos vers Jellyfin : chemins encodés (encodeURIComponent) séparés par des virgules
         *  (un tableau JSON perdait ses crochets dans qs ipc). Ouvre le choix X / Films / Séries dans l'île. */
        function jellyOffer(paths: string): void {
            var l = paths.split(",").filter(function (p) { return p.length > 0; }).map(function (p) { return decodeURIComponent(p); });
            if (l.length > 0) shell.offerJelly(l);
        }
        /** Mod+Shift+N : ouvrir la dernière notification ; Mod+Ctrl+N : l'effacer. */
        function notifOpen(): void { Notifs.openNewest(); }
        /** Mod+N : le bloc Notifications seul, dans tous les styles d'île. La carte du centre de contrôle reste sur Mod+Alt+Entrée / clic sur l'île. */
        function notifCenter(mon: string): void { shell.toggleSurface(mon, "notif"); }
        function notifDismiss(): void { Notifs.dismissNewest(); }

        function recorder(mon: string): void { shell.toggleSurface(mon, "recorder"); }
        /** Sélecteur de zone en mode vidéo (HyprQuickShot) : rend la cible choisie (nom d'écran ou « LxH+X+Y »), ou abandonne. */
        function recordTarget(token: string): void { ScreenRec.targetReady(token); }
        function recordAbort(): void { ScreenRec.targetAborted(); }

        /**
         * Quick-record keybind (SUPER+D): one button cycles the whole flow with no
         * surface. Recording → stop. Counting down → cancel. A chooser already up
         * on this monitor → dismiss. Otherwise open the standalone source chooser on
         * the focused monitor `mon`, so only that pill renders it.
         */
        function quickRecord(mon: string): void {
            // Jamais résolu ici avant (contrairement à toggleSurface) : un appel
            // IPC avec mon="" (la convention de tous les autres binds) laissait
            // quickMon vide, qui ne matchait jamais le screenName réel d'aucun
            // pill — la bulle de choix ne s'affichait donc jamais.
            if (!mon || mon.length === 0)
                mon = shell.resolveFocusedMonitor();
            if (ScreenRec.recording) {
                ScreenRec.stop();
            } else if (ScreenRec.counting) {
                ScreenRec.cancel();
            } else if (ScreenRec.quickChoosing) {
                ScreenRec.quickChoosing = false;
            } else {
                ScreenRec.quickMon = mon;
                ScreenRec.quickKind = "video";
                ScreenRec.quickChoosing = true;
            }
        }
        /** Mod+S : l'outil de capture (zone, fenêtre, écran, texte) s'ouvre directement, quel que soit le nombre d'écrans. Plus de carte de choix d'écran (retirée le 12/12/2026). */
        function quickShot(mon: string): void {
            Quickshell.execDetached([Quickshell.env("HOME") + "/.config/Scripts/system/ile/hyprquickshot-launch.sh"]);
        }
        function sysmon(mon: string): void { shell.toggleSurface(mon, "sysmon"); }
        function clipboard(mon: string): void { shell.toggleSurface(mon, "clipboard"); }
        /** Rouvre la carte de la dernière capture (annoter, flouter, épingler après coup) ; lanceur : « > Dernière capture ». */
        function lastShot(mon: string): void { Shot.reopen(mon); }
        /** Super+Alt+Suppr : demande confirmation (Oui / Non dans l'île), puis vide presse-papiers (historique + contenu courant) et corbeille. */
        function clipboardWipe(): void {
            if (WipeConfirm.active) WipeConfirm.cancel();
            else WipeConfirm.start(shell.resolveFocusedMonitor());
        }
        /** Bascule Material ↔ Glass : Super+F11 (ui-style.sh annonce lui-même le résultat par notification). */
        function toggleStyle(): void {
            const next = Ui.material ? "classic" : "material";
            Ui.setStyle(next);
        }
        function wallpaper(mon: string): void { shell.toggleSurface(mon, "wallpaper"); }
        function peek(mon: string): void { shell.peek(mon); }
        /** Referme ce qui est ouvert dans l'île. Appelée par événement (« ile hide ») depuis hypr/configs/super-raccourcis.lua
         *  quand on relâche Super après l'aide des raccourcis : ne pas la supprimer (retirée par erreur puis remise le 23/12/2026). */
        function hide(): void { shell.close(); }
        function kbd(mon: string, level: string, max: string): void { KbdBacklight.report(parseInt(level), parseInt(max)); }
        function capslock(mon: string, on: string): void { LockKeys.caps = (on === "1"); LockKeys.pulse("capslock"); }
        function numlock(mon: string, on: string): void { LockKeys.num = (on === "1"); LockKeys.pulse("numlock"); }
        function fnlock(mon: string, on: string): void { LockKeys.fn = (on === "1"); LockKeys.pulse("fnlock"); }
        /** Mode d'usage suivant (Normal, Travail, Film, Nuit) : raccourci Super+Alt+N, annoncé dans l'île. */
        function modeNext(): void { Modes.next(); }
        /** Mode présentation à la main (Super+Ctrl+P) : Ne pas déranger + écran gardé éveillé + notifications masquées ; il démarre aussi tout seul pendant un partage d'écran. */
        function presentation(): void { Presentation.toggle(); OsdMsg.text = Presentation.on ? "Mode présentation  ·  notifications coupées, écran gardé éveillé" : "Mode présentation coupé"; OsdMsg.icon = "play"; OsdMsg.target = ""; OsdMsg.pulse(); }
        /** Mode d'usage précis : normal, travail, film ou nuit. */
        function mode(id: string): void { Modes.apply(id); }
        function osdMsg(mon: string, icon: string, text: string): void { OsdMsg.text = text; OsdMsg.icon = icon; OsdMsg.target = mon; OsdMsg.pulse(); }

        /**
         * Memory saver door: drop every closed surface on every monitor right
         * away, regardless of how much of its 30s tail is left. The open
         * surface is never touched; reopening a dropped surface rebuilds it.
         */
        function unloadAll(): void { Surfaces.unloadClosed(); }

        /** Opens any surface by name, settings sub-pages included; dev and scripting door. */
        function page(mon: string, name: string): void { shell.toggleSurface(mon, name); }

        /** Ouvre une fenêtre d'appli (archiver, fusion) ; déjà ouverte, elle reprend le focus au lieu de se fermer. Porte du lanceur. */
        function showWindow(name: string): void {
            if (name === "archiver") { if (shell.archiveWinOpen) shell.focusWindowTitled("Archiver"); else shell.archiveWinOpen = true; }
            else if (name === "fusion") { if (shell.mergeWinOpen) shell.focusWindowTitled("Fusion vidéo"); else shell.mergeWinOpen = true; }
            else if (name === "calculatrice") { if (shell.calcWinOpen) shell.focusWindowTitled("Calculatrice"); else shell.calcWinOpen = true; }
        }

        /** Fenêtre « Archiver » (Mod+Alt+A). */
        function archiveWindow(): void { shell.archiveWinOpen = !shell.archiveWinOpen; }
        /** Ouvre / ferme la grande fenêtre « Fusion vidéo » (Mod+Alt+F). */
        function videoMergeWindow(): void { shell.mergeWinOpen = !shell.mergeWinOpen; }
        /** Fusion vidéo : ajoute des vidéos (chemins séparés par des retours à la ligne) et ouvre la fenêtre — Thunar ou script. */
        function videoMerge(mon: string, paths: string): void {
            VideoMerge.add(paths.split("\n").filter(function (p) { return p.length > 0; }));
            shell.mergeWinOpen = true;
        }
        /** Clic droit Thunar → Extraire ici : extrait à côté de chaque archive dans une
         *  petite fenêtre (progression, pause, annulation). Rend « ok », ou « busy » /
         *  « notarchive » : Thunar retombe alors sur thunar-extract.sh. */
        function extractHere(paths: string): string {
            var list = paths.split("\n").filter(function (l) { return l.length > 0; });
            if (Archiver.running || Archiver.items.length > 0 || !list.length) return "busy";
            Archiver.outDirCustom = "";
            Archiver.add(list);
            shell.extractPending = true;
            // Pas de fenêtre : la bulle « Extraction » de l'île montre la progression (elle disparaît à la fin).
            return "ok";
        }
        /** Fenêtre « Renommer une série » : ajoute des dossiers (un par ligne, chemins ou URL) et l'ouvre
         *  (Thunar → Renommer la série, ou glisser un dossier sur le lanceur). Sans argument : ouvre / ferme la fenêtre. */
        function renameSeries(paths: string): void {
            var list = paths.split("\n").filter(function (l) { return l.length > 0; });
            if (!list.length) { shell.renameWinOpen = !shell.renameWinOpen; return; }
            SeriesRename.add(list);
            shell.renameWinOpen = true;
        }
        /** Ouvre la fenêtre Archiver (détail, mot de passe, pause) : clic sur la bulle Extraction. */
        function extractWindow(): void { shell.archiveWinOpen = true; }
        /** Ajoute des chemins (un par ligne) à Archiver et ouvre la fenêtre (Thunar). */
        function archiveAdd(paths: string): void {
            Archiver.add(paths.split("\n").filter(function (l) { return l.length > 0; }));
            shell.archiveWinOpen = true;
        }
        /** Demande du trousseau GNOME (relais qs-keyring-prompter) : affiche la carte, ou la ferme. */
        function keyringPrompt(id: string): void { Keyring.mon = shell.resolveFocusedMonitor(); Keyring.open(id); }
        function keyringClose(): void { Keyring.close(); }
        /** Compte à rebours avant extinction / redémarrage (multi-tap.sh) : `off` ou `reboot`, durée en secondes. */
        function powerCountdown(action: string, secs: string): void { PowerCountdown.start(action, parseFloat(secs) || 5, shell.resolveFocusedMonitor()); }
        /** Ferme le compte à rebours (annulé depuis le raccourci, ou action partie). */
        function powerCountdownClose(): void { PowerCountdown.close(); }
    }
}
