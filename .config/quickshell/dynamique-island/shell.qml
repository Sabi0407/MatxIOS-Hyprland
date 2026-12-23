//@ pragma UseQApplication

import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import Quickshell.Hyprland
import "Singletons"
import "surfaces"
import "components"

/**
 * Dynamique-island top shell. Each monitor carries two layer-shell windows:
 *
 *  - `reserve` is a zero-content strip that only claims an exclusive zone the
 *    height of the rest pill, so tiled windows always sit below the pill even
 *    while it is expanded or a surface is open.
 *  - `overlay` is a full-screen transparent Overlay layer hosting the single
 *    morphing pill anchored at top-centre. The pill never moves windows and is
 *    never re-parented; it just grows in place, so every surface grows out of
 *    the rest pill instead of popping up as a separate panel.
 *
 * Input is routed by the window mask. While the pill is collapsed the mask is
 * the pill rect only, so the rest of the screen clicks through to windows.
 * While the pill is expanded (hovered/pinned) or a surface is open the mask is
 * cleared so the whole layer catches clicks. A backdrop press dismisses, and
 * keyboard focus is taken on demand so Escape closes the open surface.
 */
ShellRoot {
    id: root

    property string openMon: ""
    property string openSurface: ""
    property string peekMon: ""
    // Force l'instanciation du singleton dès le démarrage (plutôt que lors
    // de la première ouverture de la vue d'ensemble) : il doit suivre
    // l'activité même avant qu'on ouvre la vue pour la première fois.
    readonly property var _windowActivityWarm: WindowActivity
    readonly property var _hiddenWindowsWarm: HiddenWindows
    readonly property var _usbKeyWarm: UsbKey
    // SambaMount monte les 3 partages du homelab (gvfs) au démarrage et réessaie tant qu'ils ne le sont pas : il doit exister dès le début.
    readonly property var _sambaWarm: SambaMount
    // Et NightLight : son filet de sécurité (réapplique le filtre programmé
    // après une veille) et la notification à l'heure programmée doivent
    // tourner sans attendre l'ouverture de la page Réglages › Filtre de nuit.
    readonly property var _nightLightWarm: NightLight
    // Idem pour Walls : son état (liste des fonds, ajustement) doit exister avant l'ouverture du sélecteur.
    readonly property var _wallsWarm: Walls

    /**
     * Battery notification latches, change-triggered by UPower (never polled).
     * 29% and 20% each fire once as a plain toast (auto-dismiss). 15/10/5/3%
     * no longer toast at all — each crossing instead opens the persistent
     * centered card (battAlertShown below, same pattern as the Samba VPN
     * alert) fresh, even if the previous one was dismissed, and it just stays
     * up for as long as the level holds instead of a toast that repeats on a
     * timer. The latch re-arms when the battery charges or rises back above
     * 35%. Full fires once when the battery reports fully charged, so
     * charge-limited systems (e.g. an 80% cut-off) announce at their actual
     * full point.
     */
    property int battNotifiedBelow: 100
    property bool fullBattNotified: false
    property string battAlertMon: ""
    property bool battAlertDismissed: true

    /** Alertes batterie déjà données, gardées dans XDG_RUNTIME_DIR (vidé au
     *  redémarrage du PC) : relancer l'île ne renvoie pas « Batterie faible »
     *  ni la carte déjà fermée. Format : « seuil fermée pleine ». */
    FileView {
        id: battStateFile
        path: (Quickshell.env("XDG_RUNTIME_DIR") || "/tmp") + "/dynamique-island-batt"
        blockLoading: true
        printErrors: false
    }
    property bool battStateLoaded: false
    function battSave() {
        if (root.battStateLoaded)
            battStateFile.setText(root.battNotifiedBelow + " " + (root.battAlertDismissed ? 1 : 0) + " " + (root.fullBattNotified ? 1 : 0) + "\n");
    }
    onBattNotifiedBelowChanged: battSave()
    onBattAlertDismissedChanged: battSave()
    onFullBattNotifiedChanged: battSave()

    function battNote(urgency, summary, body) {
        battNoteProc.command = urgency.length > 0
            ? ["notify-send", "-a", "Dynamic-Island", "-u", urgency, summary, body]
            : ["notify-send", "-a", "Dynamic-Island", summary, body];
        battNoteProc.running = true;
    }

    /**
     * One-shot level crossings on the way down, lowest threshold first, so a
     * battery already below several levels (e.g. booting at 8%) only announces
     * the most urgent one it has passed. 29%/20% toast (plain); 15/10/5/3% open
     * the persistent centered card instead (battAlertDismissed reset to
     * false), which just stays up while the level holds — no repeat timer
     * needed any more, the card itself is the reminder.
     */
    function battCheck() {
        if (!Battery.present)
            return;
        if (!Battery.discharging) {
            root.battNotifiedBelow = 100;
            root.battAlertDismissed = true;
            return;
        }
        if (Battery.pct > 15)
            root.battAlertDismissed = true;
        // Ré-armement seulement bien au-dessus de 29 % (35 %) : un pourcentage qui oscille autour du seuil ne renvoie pas la notification.
        if (Battery.pct > 35) {
            root.battNotifiedBelow = 100;
            return;
        }
        if (Battery.pct > 29)
            return;
        var levels = [[3, "alert"], [5, "alert"], [10, "alert"], [15, "alert"], [20, "toast"], [29, "toast"]];
        for (var i = 0; i < levels.length; i++) {
            if (Battery.pct <= levels[i][0] && levels[i][0] < root.battNotifiedBelow) {
                root.battNotifiedBelow = levels[i][0];
                if (levels[i][1] === "toast") {
                    root.battNote("normal", "Batterie faible",
                        Battery.pct + "% restant — pense à brancher le chargeur.");
                } else if (levels[i][1] === "pin") {
                    // 20% : un toast normal (3s) passait inaperçu. En urgence
                    // « critical » il reste affiché jusqu'à un clic (Toast.qml
                    // n'expire jamais les critiques).
                    root.battNote("critical", "Batterie faible",
                        Battery.pct + "% restant — branche le chargeur.");
                } else {
                    root.battAlertMon = root.resolveFocusedMonitor();
                    root.battAlertDismissed = false;
                }
                break;
            }
        }
    }

    function refresh() {
        Hyprland.refreshMonitors();
        Hyprland.refreshWorkspaces();
        Hyprland.refreshToplevels();
    }

    Component.onCompleted: {
        refresh();
        void Presentation.on;   // instancie le mode présentation (suit ScreenShare)
        void Agenda.soon;       // instancie l'agenda (rappels, rendez-vous imminent)
        void WifiWatch.ready;   // instancie la surveillance du Wi-Fi (notifie perte et retour)
        void BatteryWatch.ready; // rappel « Débranchez le chargeur » (remplace battery_notify.sh)
        void WindowEvents.ready; // événements de fenêtres (remplace window-events-daemon.py et scratchpad-autohide.py)
        void DndMute.ready;      // Ne pas déranger coupe aussi le son
        void DimGuard.ready;     // rend la luminosité si l'assombrissement d'inactivité est resté coincé
        void MascotWatch.ready; // mascotte de l'île pendant l'inactivité
        void StudyPlant.ready;  // plante de révision (pousse avec le mode cours)
        void PlugWatch.ready; // réaction au branchement (chargeur, casque, USB) dans l'île
        void Ambiance.ready; // bruits d'ambiance : reprend un son lancé avant un redémarrage de l'île
        void DisplayWatch.ready; // branchement d'écrans (remplace le démon gestion-hotplug-ecrans.sh)
        void BackupUsb.present; // instancie la surveillance de la clé de sauvegarde (branchement, rappel)
        var st = (battStateFile.text() || "").trim().split(/\s+/);
        if (st.length === 3) {
            root.battNotifiedBelow = parseInt(st[0]) || 100;
            root.battAlertDismissed = st[1] === "1";
            root.fullBattNotified = st[2] === "1";
        }
        root.battStateLoaded = true;
        root.battCheck();
    }

    Process {
        id: battNoteProc
    }

    Connections {
        target: Battery
        function onPctChanged() { root.battCheck(); }
        function onDischargingChanged() { root.battCheck(); }
        function onFullChanged() {
            if (!Battery.present)
                return;
            if (Battery.full && !root.fullBattNotified) {
                root.fullBattNotified = true;
                root.battNote("normal", "Batterie pleine",
                    Battery.pct + "% — tu peux débrancher.");
            } else if (!Battery.full) {
                root.fullBattNotified = false;
            }
        }
    }

    /**
     * After an update relaunches the shell, raise a one-shot toast naming what
     * landed, so the apply ends in a confirmation instead of a silent restart. The
     * updater drops the marker just before it restarts; the short delay lets the
     * notification server own the bus before we post to it, and the marker is
     * removed as it is read so the toast only ever fires once.
     */
    Timer {
        interval: 2500
        running: true
        onTriggered: updatedToast.running = true
    }
    Process {
        id: updatedToast
        command: ["sh", "-c",
            "m=\"${XDG_STATE_HOME:-$HOME/.local/state}/dynamique-island/updated\"; [ -f \"$m\" ] || exit 0; "
            + "b=$(cat \"$m\"); rm -f \"$m\"; "
            + "gdbus call --session --dest org.freedesktop.Notifications "
            + "--object-path /org/freedesktop/Notifications "
            + "--method org.freedesktop.Notifications.Notify "
            + "Pill 0 '' 'Pill updated' \"$b\" '[]' '{}' 5000 >/dev/null 2>&1"]
    }

    PanelWindow {
        id: inhibitWin
        visible: Flags.keepAwake
        implicitWidth: 1
        implicitHeight: 1
        color: "transparent"
        exclusionMode: ExclusionMode.Ignore
        WlrLayershell.layer: WlrLayer.Background
        WlrLayershell.namespace: "dynamique-island-inhibit"
        WlrLayershell.keyboardFocus: WlrKeyboardFocus.None
        anchors { top: true; left: true }
        IdleInhibitor { window: inhibitWin; enabled: Flags.keepAwake }
    }

    /**
     * The Wayland IdleInhibitor above only pauses the compositor's own idle
     * (DPMS); hypridle runs its own timer and never sees it, so the lock still
     * fired with keep-awake on. A logind idle inhibitor is the wire hypridle
     * does respect, so hold one for as long as the flag is set.
     */
    Process {
        running: Flags.keepAwake
        // tail --pid suit l'île ($PPID du sh = quickshell) : le blocage
        // disparaît avec elle, au lieu de survivre en orphelin à chaque
        // redémarrage (« sleep infinity » laissait la veille bloquée pour de bon).
        command: ["sh", "-c", "exec systemd-inhibit --what=idle:sleep --who=Dynamic-Island --why='keep awake' --mode=block tail --pid=$PPID -f /dev/null"]
    }

    /**
     * Only these raw events can change what the pill renders (per-monitor
     * active workspace, minimized toplevels, monitor hotplug). Everything
     * else (window drags, resizes, title spam) must not trigger the triple
     * model refresh, which costs three Hyprland IPC round-trips.
     */
    readonly property var refreshEvents: ({
        workspace: true, workspacev2: true,
        createworkspace: true, createworkspacev2: true,
        destroyworkspace: true, destroyworkspacev2: true,
        moveworkspace: true, moveworkspacev2: true,
        renameworkspace: true, activespecial: true,
        focusedmon: true, focusedmonv2: true,
        openwindow: true, closewindow: true,
        movewindow: true, movewindowv2: true,
        fullscreen: true,
        monitoradded: true, monitoraddedv2: true, monitorremoved: true
    })

    Connections {
        target: Hyprland
        function onRawEvent(event) {
            if (root.refreshEvents[event.name])
                root.refresh();
        }
    }

    /**
     * Pas de flou d'Hyprland tant qu'une fenêtre est en plein écran (style Material comme verre liquide) : le flou des calques
     * (île, dock, widgets) se recalculait derrière la vidéo ou le jeu. Scripts/hypr/blur-fullscreen.sh est idempotent et
     * rétablit le flou à la sortie (sauf profil batterie). Les événements arrivent en rafale : regroupés sur 180 ms.
     */
    readonly property var blurEvents: ({
        fullscreen: true, workspace: true, workspacev2: true, focusedmon: true, focusedmonv2: true,
        closewindow: true, openwindow: true, movewindow: true, movewindowv2: true, monitoradded: true, monitorremoved: true
    })
    Process {
        id: blurFs
        command: [Quickshell.env("HOME") + "/.config/Scripts/hypr/blur-fullscreen.sh"]
        onExited: if (blurFsAgain) { blurFsAgain = false; blurFsTimer.restart(); }
    }
    property bool blurFsAgain: false
    Timer {
        id: blurFsTimer
        interval: 180
        onTriggered: { if (blurFs.running) root.blurFsAgain = true; else blurFs.running = true; }
    }
    Timer { running: true; interval: 4000; onTriggered: blurFsTimer.restart() }
    Connections {
        target: Hyprland
        function onRawEvent(event) {
            if (root.blurEvents[event.name])
                blurFsTimer.restart();
        }
    }

    /**
     * Hyprland.focusedMonitor et Hyprland.monitors restent vides tant qu'un
     * évènement Hyprland ne les a pas peuplés (même défaut déjà documenté
     * dans Workspaces.qml pour focusedWorkspace) — confirmé ici en
     * instrumentant toggleSurface : monitors.values.length restait à 0
     * plusieurs secondes après le démarrage, donc `mon` résolvait toujours
     * "", openMon ne correspondait jamais à modelData.name et AUCUNE surface
     * (Mod+W/Tab/N/P/...) ne s'affichait jamais tant qu'aucun évènement
     * Hyprland n'était survenu par ailleurs. Plutôt que de dépendre de ces
     * modèles Hyprland, un seul écran n'a de toute façon qu'un choix
     * possible : Quickshell.screens (peuplé de façon fiable dès le début,
     * c'est la même source que le modelData de chaque overlay) suffit seul
     * dans ce cas, sans dépendre de l'IPC Hyprland pour trouver le focus.
     */
    /** Écrans qui portent l'île : tous, ou seulement celui choisi dans Réglages › Apparence › Dynamic Island (s'il est branché). */
    readonly property var islandScreens: {
        var all = Quickshell.screens;
        var want = Flags.islandScreen;
        if (!want || want.length === 0) return all;
        var f = all.filter(function (s) { return s.name === want; });
        return f.length > 0 ? f : all;
    }
    /** Écran choisi pour l'île, ou "" (tous / absent). */
    readonly property string islandScreenName: (islandScreens.length < Quickshell.screens.length) ? Flags.islandScreen : ""

    function resolveFocusedMonitor() {
        if (root.islandScreenName.length > 0) return root.islandScreenName;
        if (Hyprland.focusedMonitor && Hyprland.focusedMonitor.name)
            return Hyprland.focusedMonitor.name;
        var mons = Hyprland.monitors ? Hyprland.monitors.values : [];
        for (var i = 0; i < mons.length; i++)
            if (mons[i] && mons[i].focused)
                return mons[i].name;
        var screens = Quickshell.screens;
        if (screens && screens.length === 1)
            return screens[0].name;
        if (mons.length > 0)
            return mons[0].name;
        return (screens && screens.length > 0) ? screens[0].name : "";
    }

    property double lastToggleTs: 0
    property string lastToggleKey: ""
    /**
     * Anti-rebond : rouvrir/refermer la même surface deux fois en moins de
     * 300ms (un double-appui, très courant quand la première pression ne
     * semble pas avoir eu d'effet visible pendant l'animation) casse
     * l'affichage — reproduit : ouvrir/fermer/ouvrir "launcher" à 0.3s
     * d'intervalle laisse le panneau invisible malgré un état interne
     * correct (openMon/openSurface finissent bien "ouvert"). Ignorer le
     * second appel sur la MÊME surface dans cette fenêtre absorbe le
     * double-appui sans bloquer un changement vers une AUTRE surface, qui
     * doit rester instantané.
     */
    /** Anciennes pages de réglages de l'île (retirées le 20/10/2026) : toute
     *  demande ouvre la fenêtre Réglages sur la page équivalente. */
    readonly property var reglagesRedirect: ({
        appearance: "apparence", settingsapparence: "apparence", display: "apparence",
        theme: "apparence", interface: "apparence", pywalbackend: "apparence",
        settingsoutils: "outils", settingssysteme: "systeme", capot: "ecrans",
        // Surfaces de l'île fusionnées (14/11/2026) : la page Réglages équivalente fait le même travail.
        nettoyage: "maintenance/nettoyage", sauvegardes: "maintenance/usb", backupusb: "maintenance/usb"
    })
    function openReglages(page) {
        root.reglagesPage = page;
        if (reglagesLoader.item) reglagesLoader.item.go(page);
        root.reglagesOpen = true;
    }

    function toggleSurface(mon, surface) {
        if (surface === "homelab") {
            root.close();
            if (Homelab.windowOpen) Homelab.closeWindow(); else Homelab.openWindow();
            return;
        }
        if (root.reglagesRedirect[surface] !== undefined) {
            root.close();
            root.openReglages(root.reglagesRedirect[surface]);
            return;
        }
        if (!mon || mon.length === 0)
            mon = root.resolveFocusedMonitor();
        var key = mon + "|" + surface;
        var now = Date.now();
        if (key === root.lastToggleKey && (now - root.lastToggleTs) < 300)
            return;
        root.lastToggleKey = key;
        root.lastToggleTs = now;
        if (root.openMon === mon && root.openSurface === surface) {
            root.close();
            return;
        }
        root.openMon = mon;
        root.openSurface = surface;
    }

    function openSwitcher(mon, dir) {
        if (!mon || mon.length === 0)
            mon = root.resolveFocusedMonitor();
        if (root.openMon === mon && root.openSurface === "launcher") {
            LauncherCtl.switchRequest(dir);
            return;
        }
        LauncherCtl.dir = dir;
        LauncherCtl.pending = "switch";
        root.openMon = mon;
        root.openSurface = "launcher";
    }

    function close() {
        root.openMon = "";
        root.openSurface = "";
    }

    /**
     * Carte wifi rapide (Pill.wifiCardOpen) : indépendante du système de
     * surfaces modales ci-dessus (openMon/openSurface déclenche un mode
     * plein-clavier/DropArea désactivée qui ne conviennent pas à ce panneau
     * léger normalement ouvert au survol). Même principe de bascule par
     * moniteur, état séparé.
     */
    property string wifiCardMon: ""
    /** Sous-vue demandée par IPC (voir Pill.wifiCardView) : ne vaut quelque
     *  chose que pour le moniteur de wifiCardMon, la carte y est donc forcée
     *  ouverte en même temps ; retomber à "" (bascule wifiCard) referme aussi
     *  la sous-vue. Les clics dans la carte n'y touchent jamais. */
    property string wifiCardViewReq: ""
    /** Vidéos déposées ailleurs que sur l'île (ex. sur le widget Homepage) : l'île de l'écran actif ouvre le choix du dossier Jellyfin. */
    property string jellyOfferMon: ""
    property var jellyOfferFiles: []
    function offerJelly(files) {
        root.jellyOfferMon = root.resolveFocusedMonitor();
        root.jellyOfferFiles = files;
    }
    function openWifiCardView(mon, view) {
        if (view === "homelab") {
            Homelab.openWindow();
            return;
        }
        if (root.reglagesRedirect[view] !== undefined) {
            root.openReglages(root.reglagesRedirect[view]);
            return;
        }
        if (!mon || mon.length === 0)
            mon = root.resolveFocusedMonitor();
        root.wifiCardViewReq = "";
        root.wifiCardMon = mon;
        root.wifiCardViewReq = view;
    }
    function toggleWifiCard(mon) {
        if (!mon || mon.length === 0)
            mon = root.resolveFocusedMonitor();
        var key = "wifiCard|" + mon;
        var now = Date.now();
        if (key === root.lastToggleKey && (now - root.lastToggleTs) < 300)
            return;
        root.lastToggleKey = key;
        root.lastToggleTs = now;
        root.wifiCardMon = (root.wifiCardMon === mon) ? "" : mon;
    }

    function peek(mon) {
        root.peekMon = root.peekMon === mon ? "" : mon;
        // Super+Ctrl+Espace : l'île avec l'heure se referme toute seule après quelques secondes (un second appui la ferme tout de suite).
        if (root.peekMon !== "") peekTimer.restart(); else peekTimer.stop();
    }
    Timer { id: peekTimer; interval: 4500; onTriggered: root.peekMon = "" }

    /**
     * Carte de test de débit (NetTestCard.qml) : flotte au centre de l'écran
     * comme battAlert ci-dessous plutôt que d'ancrer au pill,
     * demandé explicitement à taille fixe (même gabarit que Signal en
     * scratchpad). Un seul écran à la fois, même convention que wifiCardMon.
     */
    property string netTestMon: ""
    function toggleNetTest(mon) {
        if (!mon || mon.length === 0)
            mon = root.resolveFocusedMonitor();
        root.netTestMon = (root.netTestMon === mon) ? "" : mon;
    }
    function closeNetTest() {
        root.netTestMon = "";
    }

    /**
     * Vue d'ensemble des fenêtres par bureau (WorkspaceOverview.qml) : même
     * traitement que netTestMon ci-dessus (carte centrée, pas une surface
     * morphant ancrée au pill).
     */
    property string overviewMon: ""
    function toggleOverview(mon) {
        if (!mon || mon.length === 0)
            mon = root.resolveFocusedMonitor();
        // Surface de l'île (OverviewSurface) : même ouverture que le calendrier ou les notifications.
        root.toggleSurface(mon, "overview");
    }
    function closeOverview() {
        if (root.openSurface === "overview") root.close();
    }

    /**
     * Geste à trois doigts (input.lua, verre liquide) : la vue d'ensemble suit les doigts. Vers le haut elle sort de l'île,
     * vers le bas elle y rentre ; en lâchant, elle finit le chemin ou revient selon la distance et l'élan.
     * Hyprland envoie « ile-vue debut », « ile-vue suite <montée> », « ile-vue fin <montée> <annulé> ».
     */
    property string gestureMon: ""
    property real gestureP: -1
    property bool gestureDragging: false
    property int gestureDir: 0 // 1 = ouvre, -1 = referme, 2 = ignoré, 0 = pas encore décidé
    property real gestureStep: 0
    readonly property real gestureSpan: 240

    function overviewGesture(msg) {
        var a = msg.split(" ");
        var d = Number(a[1] || 0);
        if (a[0] === "debut") {
            gestureAnim.stop();
            root.gestureEnd();
            root.gestureDir = 0;
            return;
        }
        if (root.gestureDir === 0) {
            if (a[0] !== "suite" || Math.abs(d) < 8) return;
            var open = root.openSurface === "overview";
            if (!Ui.liquid || !((d > 0 && root.openSurface === "") || (d < 0 && open))) { root.gestureDir = 2; return; }
            var mon = open ? root.openMon : root.resolveFocusedMonitor();
            root.gestureDir = d > 0 ? 1 : -1;
            root.gestureStep = 0;
            root.gestureP = open ? 1 : 0;
            root.gestureDragging = true;
            root.gestureMon = mon;
            if (!open) { root.openMon = mon; root.openSurface = "overview"; }
        }
        if (!root.gestureDragging) return;
        if (a[0] === "suite") {
            var p = Math.max(0, Math.min(1.05, (root.gestureDir > 0 ? 0 : 1) + d / root.gestureSpan));
            root.gestureStep = p - root.gestureP;
            root.gestureP = p;
            gestureGuard.restart();
        } else if (a[0] === "fin") {
            var keep = a[2] === "1" ? root.gestureDir < 0
                : (root.gestureStep > 0.025 || (root.gestureStep > -0.025 && root.gestureP > (root.gestureDir > 0 ? 0.4 : 0.6)));
            gestureAnim.to = keep ? 1 : 0;
            gestureAnim.restart();
        }
    }
    function gestureEnd() {
        gestureGuard.stop();
        if (!root.gestureDragging) return;
        if (root.gestureP < 0.5) root.closeOverview();
        root.gestureDragging = false;
        root.gestureP = -1;
        root.gestureMon = "";
    }
    NumberAnimation {
        id: gestureAnim
        target: root; property: "gestureP"
        duration: Motion.ms(to > 0 ? 300 : 220)
        easing.type: to > 0 ? Easing.OutBack : Easing.OutCubic
        easing.overshoot: 0.8
        onFinished: root.gestureEnd()
    }
    // Fin jamais reçue (capot fermé en plein geste…) : l'île ne reste pas à mi-chemin.
    Timer { id: gestureGuard; interval: 6000; onTriggered: root.gestureEnd() }
    Connections {
        target: Hyprland
        function onRawEvent(event) {
            if (event.name !== "custom") return;
            if (event.data.indexOf("ile-vue ") === 0)
                root.overviewGesture(event.data.slice(8));
            else if (event.data.indexOf("ile ") === 0)
                root.ipcEvent(event.data.slice(4));
        }
    }

    /** Raccourcis Hyprland sans processus (22/12/2026) : keybindings.lua envoie « ile <fonction> <args…> » en événement
     *  Hyprland au lieu de lancer `qs ipc call dynamique-island …` (~25 ms et un processus par appui). Mêmes fonctions que
     *  l'IpcHandler ci-dessous ; "" = texte vide, un nombre entier devient un nombre (windows "" -1). */
    function ipcEvent(txt) {
        const args = [];
        const re = /"([^"]*)"|(\S+)/g;
        let m;
        while ((m = re.exec(txt)) !== null)
            args.push(m[1] !== undefined ? m[1] : (/^-?\d+$/.test(m[2]) ? parseInt(m[2], 10) : m[2]));
        const fn = args.shift();
        if (typeof fn !== "string" || !/^[a-zA-Z]\w*$/.test(fn) || typeof ileIpc[fn] !== "function") {
            console.warn("[ipcEvent] fonction inconnue :", txt);
            return;
        }
        ileIpc[fn].apply(ileIpc, args);
    }

    /** Lecture en cours pour l'écran de verrouillage : réécrit à
     *  chaque changement (un retour string par IPC échoue sur cette version). */
    readonly property string nowPlayingJson: JSON.stringify({
        playing: Players.playing, title: Players.title, artist: Players.artist,
        art: Players.artUrl, brand: Players.brand
    })
    onNowPlayingJsonChanged: nowPlayingFile.setText(nowPlayingJson)
    FileView {
        id: nowPlayingFile
        path: (Quickshell.env("XDG_RUNTIME_DIR") || "/tmp") + "/island-nowplaying.json"
        printErrors: false
        Component.onCompleted: setText(root.nowPlayingJson)
    }

    IpcHandler {
        id: ileIpc
        target: "dynamique-island"
        function calendar(mon: string): void { root.toggleSurface(mon, "calendar"); }
        /** Aperçu de l'animation de changement d'écran : `ipc call dynamique-island displayFx etendu|externe-seul|interne-seul|plug|unplug`. */
        function displayFx(kind: string): void { Displays.fx(kind, "Écran de démonstration"); }
        /** Essai du zoom / dézoom de l'écran externe seul : `ipc call dynamique-island screenZoom`. */
        function screenZoom(): void { Displays.fx("etendu", "Écran de démonstration"); }
        /** Anneaux autour du curseur pour le retrouver : `ipc call dynamique-island findCursor`. */
        function findCursor(): void { cursorFinder.show(); }
        /** Passe en Portable seul et prévient qu'on peut débrancher l'écran externe (bouton du dock, Super+Ctrl+Maj+D). */
        function unplugScreen(): void { Displays.unplugSafe(); }
        /** Fenêtre Git (Mod+Alt+G, clic sur la bulle GitHub). */
        function gitWindow(): void { root.gitWinOpen = !root.gitWinOpen; }
        /** Fenêtre « Mise à jour homelab » (tuile « Mettre à jour » du widget) : ouvre ou ferme. */
        /** Aperçu plein écran de l'écran de verrouillage (sans verrouiller) : `qs ipc call dynamique-island lockPreview`. */
        function lockPreview(): void { if (Preview.lockOpen) Preview.closeLock(); else Preview.openLock(); }
        /** Essaie un style de l'île 8 s : `… tryFace dynamicv2|minimal|stripmin`. */
        function tryFace(face: string): void { Preview.tryFace(face); }
        /** Fenêtre « Mises à jour en direct » : `qs ipc call dynamique-island updateLive pc|homelab`. */
        function updateLive(tab: string): void { if (Updates.liveOpen) Updates.liveOpen = false; else Updates.openLive(tab, ""); }
        /** Ouvre (sans jamais fermer) la fenêtre « Mises à jour en direct » : bouton « Voir le détail » des notifications de fin de mise à jour. */
        function updateLiveOpen(tab: string): void { Updates.openLive(tab, ""); }
        function homelabWindow(): void { if (Homelab.windowOpen) Homelab.closeWindow(); else Homelab.openWindow(); }
        /** Fenêtre « Réglages » (Super+Alt+S), façon impasto. */
        function settings(): void { root.reglagesPage = ""; root.reglagesOpen = !root.reglagesOpen; }
        /** Ouvre la fenêtre Réglages sur une page (apparence, systeme, raccourcis, sauvegarde). */
        function settingsPage(page: string): void { root.openReglages(page); }
        /** Visualiseur d'image au centre de l'écran (presse-papier › Prévisualiser) : `imageView <fichier> <écran>`. */
        function imageView(path: string, mon: string): void { root.viewMon = mon; root.viewPath = path; root.viewOpen = path.length > 0; }
        function launcher(mon: string): void { root.toggleSurface(mon, "launcher"); }
        /** Alt+Tab : sélecteur de fenêtres par récence (lanceur en mode « @ »). dir = 1 suivante, -1 précédente ;
         *  un nouvel appel pendant qu'il est ouvert fait avancer la sélection, relâcher Alt valide. */
        function windows(mon: string, dir: int): void { root.openSwitcher(mon, dir); }
        function power(mon: string): void { root.toggleSurface(mon, "power"); }
        function battery(mon: string): void { root.toggleSurface(mon, "battery"); }
        function wifiCard(mon: string): void { root.toggleWifiCard(mon); }
        function netTestCard(mon: string): void { root.toggleNetTest(mon); }
        function overview(mon: string): void { root.toggleOverview(mon); }
        function wifiCardView(mon: string, view: string): void { root.openWifiCardView(mon, view); }
        /** Propose d'envoyer ces vidéos vers Jellyfin : chemins encodés (encodeURIComponent) séparés par des virgules
         *  (un tableau JSON perdait ses crochets dans qs ipc). Ouvre le choix X / Films / Séries dans l'île. */
        function jellyOffer(paths: string): void {
            var l = paths.split(",").filter(function (p) { return p.length > 0; }).map(function (p) { return decodeURIComponent(p); });
            if (l.length > 0) root.offerJelly(l);
        }
        /** Mod+Shift+N : ouvrir la dernière notification ; Mod+Ctrl+N : l'effacer. */
        function notifOpen(): void { Notifs.openNewest(); }
        /** Mod+N : le bloc Notifications seul, dans tous les styles d'île. La carte du centre de contrôle reste sur Mod+Alt+Entrée / clic sur l'île. */
        function notifCenter(mon: string): void { root.toggleSurface(mon, "notif"); }
        function notifDismiss(): void { Notifs.dismissNewest(); }

        function recorder(mon: string): void { root.toggleSurface(mon, "recorder"); }
        function record(mon: string): void { root.toggleSurface(mon, "recorder"); }
        /** Stop sec, sans passer par le cycle de quickRecord (choisir/annuler
         *  aussi sur ce même bouton) : un raccourci dédié qui ne fait QUE
         *  arrêter, sans ambiguïté si un autre état était actif. */
        function recordStop(mon: string): void { ScreenRec.stop(); }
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
                mon = root.resolveFocusedMonitor();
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
        function sysmon(mon: string): void { root.toggleSurface(mon, "sysmon"); }
        /** Bruits d'ambiance : `ambiance pluie` lance/arrête un son, `ambiance stop` coupe tout, sans argument ouvre la fenêtre. */
        function ambiance(name: string): void {
            if (name === "stop") Ambiance.stop();
            else if (name === "") root.ambianceWinOpen = !root.ambianceWinOpen;
            else Ambiance.toggle(name);
        }
        function system(mon: string): void { root.toggleSurface(mon, "sysmon"); }
        function clipboard(mon: string): void { root.toggleSurface(mon, "clipboard"); }
        /** Rouvre la carte de la dernière capture (annoter, flouter, épingler après coup) ; lanceur : « > Dernière capture ». */
        function lastShot(mon: string): void { Shot.reopen(mon); }
        /** Super+Alt+Suppr : demande confirmation (Oui / Non dans l'île), puis vide presse-papiers (historique + contenu courant) et corbeille. */
        function clipboardWipe(): void {
            if (WipeConfirm.active) WipeConfirm.cancel();
            else WipeConfirm.start(root.resolveFocusedMonitor());
        }
        /** Bascule Material ↔ Glass : Super+F11 (ui-style.sh annonce lui-même le résultat par notification). */
        function toggleStyle(): void {
            const next = Ui.material ? "classic" : "material";
            Ui.setStyle(next);
        }
        function wallpaper(mon: string): void { root.toggleSurface(mon, "wallpaper"); }
        function media(mon: string): void {
            if (Players.list.length > 0)
                root.toggleSurface(mon, "media");
        }
        function peek(mon: string): void { root.peek(mon); }
        function hide(): void { root.close(); }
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
        function page(mon: string, name: string): void { root.toggleSurface(mon, name); }

        /** Ouvre une fenêtre d'appli (archiver, fusion) ; déjà ouverte, elle reprend le focus au lieu de se fermer. Porte du lanceur. */
        function showWindow(name: string): void {
            if (name === "archiver") { if (root.archiveWinOpen) root.focusWindowTitled("Archiver"); else root.archiveWinOpen = true; }
            else if (name === "fusion") { if (root.mergeWinOpen) root.focusWindowTitled("Fusion vidéo"); else root.mergeWinOpen = true; }
            else if (name === "calculatrice") { if (root.calcWinOpen) root.focusWindowTitled("Calculatrice"); else root.calcWinOpen = true; }
            else if (name === "ambiance") { if (root.ambianceWinOpen) root.focusWindowTitled("Ambiance"); else root.ambianceWinOpen = true; }
        }
        /** Ouvre / ferme la fenêtre « Calculatrice ». */
        function calculatorWindow(): void { root.calcWinOpen = !root.calcWinOpen; }
        /** Mascotte d'essai : `mascot sleep` (bâille puis dort), `mascot peek` (sort la tête), `mascot off` (retour à la normale). */
        /** Plante de révision : `plant 60` ajoute 60 min, `plant fane` bascule l'air fané, `plant reset` repart de la graine. */
        function plant(arg: string): string { StudyPlant.test(arg); return StudyPlant.summary; }
        /** État de la mascotte et des promenades (diagnostic, JSON). */
        function mascotState(): string { return MascotWatch.stateText(); }
        /** Mascotte : `peek` / `sleep` pour la voir sans attendre, `off` pour l'arrêter, `startle` / `joy` pour essayer une réaction,
         *  `hat:noel` / `hat:fete` / `hat:halloween` / `hat:aucun` pour essayer un accessoire (`hat:` = selon la date),
         *  `walk` pour la voir partir en promenade sur la fenêtre active, `aquarium` pour 20 s d'aquarium. */
        function mascot(state: string): void {
            if (state === "off") MascotWatch.clear();
            else if (state === "startle" || state === "joy") MascotWatch.poke(state);
            else if (state.indexOf("hat:") === 0) { MascotWatch.hatForce = state.slice(4); MascotWatch.demo("peek"); }
            else if (state === "walk") MascotWatch.walkNow();
            else if (state === "aquarium") MascotWatch.aquariumNow();
            else MascotWatch.demo(state === "peek" ? "peek" : "sleep");
        }
        /** Ouvre / ferme la fenêtre « Ambiance » (Super+Alt+Z). */
        function ambianceWindow(): void { root.ambianceWinOpen = !root.ambianceWinOpen; }

        /** Fenêtre « Archiver » (Mod+Alt+A). */
        function archiveWindow(): void { root.archiveWinOpen = !root.archiveWinOpen; }
        /** Ouvre / ferme la grande fenêtre « Fusion vidéo » (Mod+Alt+F). */
        function videoMergeWindow(): void { root.mergeWinOpen = !root.mergeWinOpen; }
        /** Fusion vidéo : ajoute des vidéos (chemins séparés par des retours à la ligne) et ouvre la fenêtre — Thunar ou script. */
        function videoMerge(mon: string, paths: string): void {
            VideoMerge.add(paths.split("\n").filter(function (p) { return p.length > 0; }));
            root.mergeWinOpen = true;
        }
        /** Clic droit Thunar → Extraire ici : extrait à côté de chaque archive dans une
         *  petite fenêtre (progression, pause, annulation). Rend « ok », ou « busy » /
         *  « notarchive » : Thunar retombe alors sur thunar-extract.sh. */
        function extractHere(paths: string): string {
            var list = paths.split("\n").filter(function (l) { return l.length > 0; });
            if (Archiver.running || Archiver.items.length > 0 || !list.length) return "busy";
            Archiver.outDirCustom = "";
            Archiver.add(list);
            root.extractPending = true;
            // Pas de fenêtre : la bulle « Extraction » de l'île montre la progression (elle disparaît à la fin).
            return "ok";
        }
        /** Fenêtre « Renommer une série » : ajoute des dossiers (un par ligne, chemins ou URL) et l'ouvre
         *  (Thunar → Renommer la série, ou glisser un dossier sur le lanceur). Sans argument : ouvre / ferme la fenêtre. */
        function renameSeries(paths: string): void {
            var list = paths.split("\n").filter(function (l) { return l.length > 0; });
            if (!list.length) { root.renameWinOpen = !root.renameWinOpen; return; }
            SeriesRename.add(list);
            root.renameWinOpen = true;
        }
        /** Ouvre la fenêtre Archiver (détail, mot de passe, pause) : clic sur la bulle Extraction. */
        function extractWindow(): void { root.archiveWinOpen = true; }
        /** Ajoute des chemins (un par ligne) à Archiver et ouvre la fenêtre (Thunar). */
        function archiveAdd(paths: string): void {
            Archiver.add(paths.split("\n").filter(function (l) { return l.length > 0; }));
            root.archiveWinOpen = true;
        }
        /** Demande du trousseau GNOME (relais qs-keyring-prompter) : affiche la carte, ou la ferme. */
        function keyringPrompt(id: string): void { Keyring.mon = root.resolveFocusedMonitor(); Keyring.open(id); }
        function keyringClose(): void { Keyring.close(); }
        /** Compte à rebours avant extinction / redémarrage (multi-tap.sh) : `off` ou `reboot`, durée en secondes. */
        function powerCountdown(action: string, secs: string): void { PowerCountdown.start(action, parseFloat(secs) || 5, root.resolveFocusedMonitor()); }
        /** Ferme le compte à rebours (annulé depuis le raccourci, ou action partie). */
        function powerCountdownClose(): void { PowerCountdown.close(); }

        /**
         * The two halves of the SUPER+M minimize toggle, driven by the
         * minimize-toggle script which has already read the focused window. A
         * desktop window drops into the minimized stash; a window already stashed
         * comes back to the workspace it is handed, so the same key hides and
         * restores. Both target the window by address so they act on the one the
         * user pressed on, not whatever the compositor calls active afterwards.
         */
        function minimizeWindow(addr: string): void {
            Hyprland.dispatch('hl.dsp.window.move({ workspace = "special:minimized", follow = false, window = "address:' + addr + '" })');
        }
        function restoreWindow(arg: string): void {
            var p = arg.split("|");
            if (p.length < 2 || p[0].length === 0)
                return;
            Hyprland.dispatch('hl.dsp.window.move({ workspace = "' + p[1] + '", window = "address:' + p[0] + '" })');
        }
    }

    /** Fenêtre « Réglages » (Super+Alt+S) : vraie fenêtre flottante, l'île
     *  reste visible et change en direct pendant les réglages. */
    property bool reglagesOpen: false
    property string reglagesPage: ""
    FloatingWindow {
        id: reglagesWin
        visible: root.reglagesOpen
        title: "Réglages"
        // Taille d'ouverture : la dernière que tu as laissée (sinon 900×560) ; minimum 520×440 (la page s'adapte : barre latérale réduite, lignes empilées).
        // Liée (et non posée après coup) : le compositeur prend la taille de la première image.
        implicitWidth: Flags.reglagesW >= 520 ? Flags.reglagesW : 900
        implicitHeight: Flags.reglagesH >= 440 ? Flags.reglagesH : 560
        minimumSize: Qt.size(520, 440)
        color: "transparent"
        onVisibleChanged: if (!visible) root.reglagesOpen = false
        onClosed: root.reglagesOpen = false
        // Mémorise la taille 0,6 s après la fin d'un redimensionnement (pas à chaque pixel).
        Timer {
            id: reglagesSizeSave
            interval: 600
            onTriggered: {
                if (!reglagesWin.visible || reglagesWin.width < 520 || reglagesWin.height < 440) return;
                if (Flags.reglagesW !== reglagesWin.width) Flags.reglagesW = reglagesWin.width;
                if (Flags.reglagesH !== reglagesWin.height) Flags.reglagesH = reglagesWin.height;
            }
        }
        onWidthChanged: if (visible) reglagesSizeSave.restart()
        onHeightChanged: if (visible) reglagesSizeSave.restart()
        // Construit à l'ouverture, détruit à la fermeture.
        Loader {
            id: reglagesLoader
            anchors.fill: parent
            active: root.reglagesOpen
            // Chargé par adresse et non par type : un `sourceComponent: ReglagesPanel {}` fait compiler la trentaine de
            // pages Réglages (8 500 lignes) à CHAQUE démarrage de l'île, alors qu'elles ne servent qu'à l'ouverture.
            Component.onCompleted: setSource(Qt.resolvedUrl("components/ReglagesPanel.qml"),
                { section: Qt.binding(function () { return root.reglagesPage || "apparence"; }) })
            onLoaded: item.closeRequested.connect(function () { root.reglagesOpen = false; })
        }
    }

    /** Fenêtre « Mise à jour homelab » : serveurs, paquets, options, avancement. Fermée pendant une mise à jour,
     *  elle ne l'arrête pas : l'avancement reste affiché dans l'île, à la place de l'heure (ArchMenu). La version terminal reste `maj-serveurs`. */
    FloatingWindow {
        id: hlWin
        visible: Homelab.windowOpen
        title: "Mise à jour homelab"
        implicitWidth: 720
        implicitHeight: 660
        color: Ui.winWindow
        onVisibleChanged: if (!visible) Homelab.windowOpen = false
        onClosed: Homelab.windowOpen = false
        HomelabWindow {
            anchors.fill: parent
            onCloseRequested: Homelab.closeWindow()
        }
    }

    /** Aperçu PLEIN ÉCRAN de l'écran de verrouillage (Réglages › Verrouillage › Aperçu) : c'est le vrai LockPreview, jamais un verrouillage.
     *  Se ferme au clic, à Échap ou après 12 s. */
    PanelWindow {
        id: lockPrevWin
        visible: Preview.lockOpen
        screen: Quickshell.screens.find(function (sc) { return sc.name === FocusMon.name; }) || Quickshell.screens[0]
        anchors { top: true; bottom: true; left: true; right: true }
        exclusionMode: ExclusionMode.Ignore
        WlrLayershell.layer: WlrLayer.Overlay
        WlrLayershell.keyboardFocus: Preview.lockOpen ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None
        WlrLayershell.namespace: "island-lock-preview"
        color: "black"
        Item {
            anchors.fill: parent
            focus: true
            Keys.onEscapePressed: Preview.closeLock()
            MouseArea { anchors.fill: parent; onClicked: Preview.closeLock() }
            Loader {
                id: lpLoader
                anchors.centerIn: parent
                width: Math.min(parent.width, parent.height * 16 / 9)
                height: width * 9 / 16
                active: Preview.lockOpen
                source: "file://" + Quickshell.env("HOME") + "/.config/quickshell/lock/LockPreview.qml"
                onLoaded: {
                    item.width = Qt.binding(function () { return lpLoader.width; });
                    item.wallSource = Qt.binding(function () { return lockPrevWin.wallSrc; });
                }
            }
            Text {
                anchors.horizontalCenter: parent.horizontalCenter
                anchors.bottom: parent.bottom
                anchors.bottomMargin: 18
                text: "Aperçu de l'écran de verrouillage · clic ou Échap pour fermer"
                color: Qt.rgba(1, 1, 1, 0.55)
                font.family: Theme.fontUi
                font.pixelSize: 12
            }
        }
        // fond d'écran actuel (image fixe si c'est une vidéo)
        readonly property string wallPath: (wallFileView.text() || "").trim()
        readonly property string wallSrc: wallPath.length === 0 ? ""
            : "file://" + (/\.(png|jpe?g|webp|bmp|avif)$/i.test(wallPath) ? wallPath : Quickshell.env("HOME") + "/.local/state/dynamique-island-wallpaper-still.png")
    }
    FileView {
        id: wallFileView
        path: Quickshell.env("HOME") + "/.local/state/dynamique-island-wallpaper"
        watchChanges: true
        onFileChanged: reload()
        printErrors: false
    }

    /** Visualiseur d'image (presse-papier › Prévisualiser) : l'image seule, au centre de l'écran, à une taille lisible
     *  sans être envahissante. Se ferme dès que le focus part ailleurs (clic à côté, autre fenêtre), à Échap ou au clic. */
    property bool viewOpen: false
    property string viewPath: ""
    property string viewMon: ""
    PanelWindow {
        id: viewWin
        visible: root.viewOpen
        screen: Quickshell.screens.find(function (sc) { return sc.name === root.viewMon; }) || Quickshell.screens[0]
        readonly property real s: screen ? (screen.height / 1080) * Flags.scaleFor(screen.name) : 1
        readonly property real maxW: (screen ? screen.width : 1920) * 0.5
        readonly property real maxH: (screen ? screen.height : 1080) * 0.6
        readonly property real nw: viewImg.implicitWidth > 0 ? viewImg.implicitWidth : 480
        readonly property real nh: viewImg.implicitHeight > 0 ? viewImg.implicitHeight : 320
        /** 1:1 par défaut ; agrandi jusqu'à 3× si l'image est minuscule (≥ 360 px de large) ; réduit pour tenir dans l'écran. */
        readonly property real k: Math.min(maxW / nw, maxH / nh, Math.max(1, Math.min(3, 360 * s / nw)))
        readonly property real pad: 10 * s
        implicitWidth: Math.round(nw * k + 2 * pad + 80 * s)
        implicitHeight: Math.round(nh * k + 2 * pad + 80 * s)
        exclusionMode: ExclusionMode.Ignore
        color: "transparent"
        WlrLayershell.layer: WlrLayer.Overlay
        WlrLayershell.keyboardFocus: root.viewOpen ? WlrKeyboardFocus.OnDemand : WlrKeyboardFocus.None
        WlrLayershell.namespace: "island-image-view"

        HyprlandFocusGrab {
            windows: [viewWin]
            active: root.viewOpen
            onCleared: root.viewOpen = false
        }

        Item {
            anchors.fill: parent
            focus: true
            Keys.onEscapePressed: root.viewOpen = false
            CardFrame {
                s: viewWin.s
                shown: root.viewOpen
                anchors.centerIn: parent
                width: Math.round(viewWin.nw * viewWin.k + 2 * viewWin.pad)
                height: Math.round(viewWin.nh * viewWin.k + 2 * viewWin.pad)
                Image {
                    id: viewImg
                    anchors.centerIn: parent
                    width: Math.round(implicitWidth * viewWin.k)
                    height: Math.round(implicitHeight * viewWin.k)
                    source: root.viewOpen && root.viewPath.length ? "file://" + root.viewPath : ""
                    fillMode: Image.PreserveAspectFit
                    smooth: true
                    cache: false
                }
                MouseArea { anchors.fill: parent; onClicked: root.viewOpen = false }
            }
        }
    }

    /** Fenêtre « Mises à jour en direct » : étapes (pacman, AUR, Flatpak) ou serveurs (Arr…) et journal en temps réel, au centre de l'écran. */
    FloatingWindow {
        id: updLiveWin
        visible: Updates.liveOpen
        title: "Mises à jour en direct"
        implicitWidth: 680
        implicitHeight: 600
        color: Ui.winWindow
        onVisibleChanged: if (!visible) Updates.liveOpen = false
        onClosed: Updates.liveOpen = false
        UpdateLiveWindow {
            anchors.fill: parent
            onCloseRequested: Updates.liveOpen = false
        }
    }

    /** Fenêtre « Git » : état, 10 derniers commits, synchroniser, annuler
     *  le dernier commit pas encore envoyé. */
    property bool gitWinOpen: false
    FloatingWindow {
        id: gitWin
        visible: root.gitWinOpen
        title: "Git"
        implicitWidth: 560
        implicitHeight: 620
        color: Ui.winWindow
        onVisibleChanged: if (!visible) root.gitWinOpen = false
        onClosed: root.gitWinOpen = false
        GitWindow {
            anchors.fill: parent
            onCloseRequested: root.gitWinOpen = false
        }
    }

    /** Donne le focus à la fenêtre de l'île qui porte ce titre exact (voir showWindow). */
    function focusWindowTitled(title) {
        Quickshell.execDetached(["hyprctl", "dispatch", "hl.dsp.focus({ window = \"title:^" + title + "$\" })"]);
    }

    /** Fenêtre « Archiver » (Mod+Alt+A, clic droit Thunar → Archiver…). */
    property bool archiveWinOpen: false
    /** « Extraire ici » demandé : l'extraction démarre dès que les tailles sont connues (voir archiveWin.tryStart). */
    property bool extractPending: false
    FloatingWindow {
        id: archiveWin
        visible: root.archiveWinOpen
        title: "Archiver"
        implicitWidth: 560
        implicitHeight: 620
        color: Ui.winWindow
        // Fermée en pause : l'extraction reprend (suspendue et invisible, elle resterait bloquée).
        onVisibleChanged: if (!visible) { root.archiveWinOpen = false; if (Archiver.running && Archiver.paused) Archiver.togglePause(); }
        // Fermeture demandée par Hyprland (killactive) : sans ça, la liaison
        // visible: root.archiveWinOpen rouvrait la fenêtre aussitôt.
        onClosed: root.archiveWinOpen = false
        ArchiveWindow {
            anchors.fill: parent
            onCloseRequested: root.archiveWinOpen = false
        }
        // Option « Fermer après l'archivage » : la notification « Archive créée »
        // (avec « Afficher dans le dossier ») reste là.
        Connections {
            target: Archiver
            function onSucceeded() { root.extractPending = false; if (Flags.archiveAutoClose) root.archiveWinOpen = false; }
        }
        // « Extraire ici » (Thunar) : les tailles se calculent d'abord, l'extraction part quand tout est prêt, sans ouvrir la fenêtre
        // (la bulle de l'île montre la progression). Elle ne s'ouvre que pour un mot de passe, ou au clic sur la bulle.
        // Une liste qui n'est pas faite que d'archives n'est pas extraite ici.
        Connections {
            target: Archiver
            // callLater : démarrer depuis ce signal modifiait canStart pendant son propre calcul.
            function onCanStartChanged() { Qt.callLater(archiveWin.tryStart); }
            function onExtractModeChanged() { Qt.callLater(archiveWin.tryStart); }
            function onNeedPasswordChanged() { if (Archiver.needPassword && Archiver.lastExtract) root.archiveWinOpen = true; }
        }
        function tryStart() {
            if (!root.extractPending || !Archiver.canStart) return;
            root.extractPending = false;
            if (!Archiver.extractMode) { Archiver.clear(); return; }
            Archiver.start();
        }
    }

    /** Grande fenêtre « Fusion vidéo » (Mod+Alt+F) : vraie fenêtre flottante, taille Thunar, où glisser des vidéos depuis le gestionnaire de fichiers. */
    property bool mergeWinOpen: false
    FloatingWindow {
        id: mergeWin
        visible: root.mergeWinOpen
        title: "Fusion vidéo"
        implicitWidth: 560
        implicitHeight: 620
        color: Ui.winWindow
        onVisibleChanged: if (!visible) root.mergeWinOpen = false
        // Fermeture demandée par Hyprland (killactive) : sans ça, la liaison visible: root.mergeWinOpen rouvrait la fenêtre aussitôt.
        onClosed: root.mergeWinOpen = false
        VideoMergeWindow {
            id: mergeView
            anchors.fill: parent
            onCloseRequested: root.mergeWinOpen = false
        }
    }

    /** Fenêtre « Calculatrice » (lanceur, voir CalculatorWindow.qml). */
    property bool ambianceWinOpen: false
    FloatingWindow {
        id: ambianceWin
        visible: root.ambianceWinOpen
        title: "Ambiance"
        implicitWidth: 560
        implicitHeight: 570
        color: Ui.winWindow
        onVisibleChanged: if (!visible) root.ambianceWinOpen = false
        onClosed: root.ambianceWinOpen = false
        AmbianceWindow {
            anchors.fill: parent
            onCloseRequested: root.ambianceWinOpen = false
        }
    }

    property bool calcWinOpen: false
    FloatingWindow {
        id: calcWin
        visible: root.calcWinOpen
        title: "Calculatrice"
        implicitWidth: 340
        implicitHeight: 560
        color: Ui.winWindow
        onVisibleChanged: if (!visible) root.calcWinOpen = false
        onClosed: root.calcWinOpen = false
        CalculatorWindow {
            anchors.fill: parent
            onCloseRequested: root.calcWinOpen = false
        }
    }

    /** Fenêtre « Renommer une série » (voir SeriesRenameWindow.qml). */
    property bool renameWinOpen: false
    FloatingWindow {
        id: renameWin
        visible: root.renameWinOpen
        title: "Renommer"
        implicitWidth: 560
        implicitHeight: 620
        color: Ui.winWindow
        onVisibleChanged: if (!visible) root.renameWinOpen = false
        onClosed: root.renameWinOpen = false
        SeriesRenameWindow {
            anchors.fill: parent
            onCloseRequested: root.renameWinOpen = false
        }
    }

    /** Panneau Homepage : grande carte qui sort du milieu du bord droit au passage de la souris. */
    HomepagePanel {}
    // Fond d'écran (publié par scripts/wallpaper.sh, voir WallpaperLayer.qml).
    WallpaperLayer {}
    // Barre fine : dock du bas (voir BottomDock.qml).
    BottomDock {}
    // Barre fine : capture d'écran et enregistrement vidéo en bas à gauche (voir CaptureCorner.qml).
    CaptureCorner {}
    // Barre fine : volume, luminosité et son par appli en bas à droite (voir SoundCorner.qml).
    SoundCorner {}
    // Place réservée aux docks sans masquage automatique (voir DockReserve.qml).
    DockReserve {}
    // Effet de transition quand le mode d'écran change ou qu'un écran est branché / débranché.
    DisplayFx {}
    // Zoom / dézoom de l'écran externe (instantané qui rétrécit puis revient) au même moment.
    ScreenZoom {}
    // Coins d'écran arrondis.
    ScreenCorners {}
    // Anneaux autour du curseur (souris secouée ou `ipc call dynamique-island findCursor`).
    CursorFinder { id: cursorFinder }


    /** Aquarium de méduses avant l'extinction de l'écran, sur tous les écrans (affiché seulement à ce moment). */
    Variants {
        model: Quickshell.screens
        Aquarium {}
    }

    /** Promenade de la mascotte sur le bord de la fenêtre active, une fenêtre par écran de l'île (affichée seulement pendant la promenade). */
    Variants {
        model: root.islandScreens
        MascotWalker {}
    }

    /** Cadre de l'enregistrement vidéo : voile + grand chiffre pendant le compte à rebours, liseré rouge autour de la zone ensuite. */
    Variants {
        model: Quickshell.screens
        RecFrame {}
    }

    Variants {
        model: root.islandScreens

        PanelWindow {
            id: reserve
            required property var modelData
            readonly property real s: modelData ? (modelData.height / 1080) * Flags.scaleFor(modelData.name) : 1
            readonly property real topGap: 8 * Flags.gapFor(modelData ? modelData.name : "") * s
            /**
             * Reserved-band ceiling with auto-hide off. A full-footprint reserve
             * (hover 58, quick-record 76) cost too much window space, so this is
             * just the resting face plus the transient OSD ring (44): the flashes
             * that actually cover windows (workspace/volume/brightness/record)
             * stay clear, while the cursor-driven hover (58) may still dip past
             * the band by a few pixels.
             */
            readonly property real restFaceH: 44 * s

                        /** Trimming the reserved band below the pill's bottom lets windows climb, so App gap sets the pill-to-window air without touching the desktop gaps_out. The strip face docks flush to the screen top (its own topGap is zero), so it never adds the margin. */
            readonly property real reservedH: Flags.mainDisplay === "stripmin"
                ? Math.max(0, restFaceH - 12 * (1 - Flags.appGap) * s)
                : Math.max(0, restFaceH + topGap - 12 * (1 - Flags.appGap) * s)

            screen: modelData
            color: "transparent"
            exclusionMode: ExclusionMode.Normal
            exclusiveZone: Flags.autoHide ? 0 : reservedH
            aboveWindows: true

            anchors { top: Flags.islandEdge !== "bottom"; bottom: Flags.islandEdge === "bottom"; left: true; right: true }
            implicitHeight: Flags.autoHide ? 0 : reservedH

            mask: emptyReserve
            Region { id: emptyReserve }
        }
    }

    Variants {
        model: root.islandScreens

        PanelWindow {
            id: overlay
            required property var modelData
            readonly property real s: modelData ? (modelData.height / 1080) * Flags.scaleFor(modelData.name) : 1
            readonly property real topGap: 8 * Flags.gapFor(modelData ? modelData.name : "") * s
            /** Île en bas de l'écran (Flags.islandEdge) : elle s'ancre en bas et grandit vers le haut. */
            readonly property bool atBottom: Flags.islandEdge === "bottom"
            readonly property string surface: root.openMon === modelData.name ? root.openSurface : ""
            readonly property bool surfaceOpen: surface.length > 0
            /** Batterie critique (15/10/5/3%, voir root.battCheck) : même
             *  carte centrée persistante que l'alerte Samba, pas un toast qui
             *  disparaîtrait avant d'être vu. */
            readonly property bool battAlertShown: Battery.present && Battery.discharging
                && Battery.pct <= 15 && !root.battAlertDismissed && root.battAlertMon === modelData.name
            /** Carte de test de débit, voir root.netTestMon. */
            readonly property bool netTestShown: root.netTestMon === modelData.name
            /** Vue d'ensemble des fenêtres par bureau, voir root.overviewMon. */
            readonly property bool overviewShown: root.overviewMon === modelData.name
            readonly property bool overviewSurface: root.openMon === modelData.name && root.openSurface === "overview"
            /** La carte wifi (vue de base ou sous-vue : liste des réseaux,
             *  appareils bluetooth...) compte aussi comme modale : masque
             *  plein écran pour qu'un clic à l'extérieur la referme, comme
             *  une surface. Sans wifiCardOpen ici, la carte ouverte en vue de
             *  base (pas encore de sous-vue) ne captait aucun clic — celui-ci
             *  traversait tout droit vers la fenêtre en dessous, donc
             *  "cliquer dans le vide" ne fermait jamais rien. Le message VPN
             *  centré et l'alerte batterie critique aussi, tant qu'ils sont
             *  affichés. */
            readonly property bool modal: surfaceOpen || pill.held || pill.quickChoosing
            /** Île au repos : la mascotte peut sortir (et partir en promenade, voir MascotWalker). */
            readonly property bool mascotRestOk: pill.mode === "rest" && !overlay.monFullscreen && !overlay.modal && !Flags.autoHide
            onMascotRestOkChanged: MascotWatch.setRestOk(modelData.name, mascotRestOk)
            Component.onCompleted: MascotWatch.setRestOk(modelData.name, mascotRestOk)
                || ((pill.wifiCardView !== "" || pill.wifiCardOpen) && !pill.wifiCardPinned)
                || battAlertShown || netTestShown || overviewShown || pill.archMenuHere

            /**
             * True while this monitor's active workspace reports a fullscreen
             * client. The pill then retracts off the top edge and the whole
             * layer becomes click-through so fullscreen content owns the screen.
             */
            readonly property bool monFullscreen: {
                var mons = Hyprland.monitors.values;
                for (var i = 0; i < mons.length; i++) {
                    if (mons[i].name === modelData.name) {
                        var ws = mons[i].activeWorkspace;
                        var o = ws ? ws.lastIpcObject : null;
                        return o ? !!o.hasfullscreen : false;
                    }
                }
                return false;
            }

            onMonFullscreenChanged: if (monFullscreen) {
                if (root.openMon === modelData.name) root.close();
                if (root.peekMon === modelData.name) root.peekMon = "";
                pill.pinned = false;
            }

            screen: modelData
            color: "transparent"
            exclusionMode: ExclusionMode.Ignore
            WlrLayershell.layer: WlrLayer.Overlay
            // pkexec (AuthAgent) et clé USB chiffrée : clavier « à la demande », comme les phrases SSH / Samba — on peut
            // cliquer ailleurs (Proton Pass…) chercher le mot de passe sans que l'île garde le clavier ; cliquer dans le champ le lui rend.
            // Notification avec réponse en ligne (Telegram…) : clavier « à la
            // demande » — cliquer dans le champ « Répondre » donne le clavier
            // à l'île, sans le voler aux autres fenêtres autrement.
            WlrLayershell.keyboardFocus: (!JellyNow.keysFree && ((surfaceOpen && surface !== "apercu") || pill.quickChoosing || pill.recRenameOpen || (pill.keyringHere && !Keyring.passive) || pill.powerHere || pill.wipeHere || (pill.wifiCardView !== "" && !pill.wifiCardPinned) || battAlertShown || netTestShown || overviewShown || pill.archMenuHere)) ? WlrKeyboardFocus.Exclusive
                : ((pill.toastActive && Notifs.popups.some(function (n) { return n && n.hasInlineReply; })) || pill.wifiCardOpen || (pill.keyringHere && Keyring.passive) || pill.authOpen || pill.usbUnlockHere
                   ? WlrKeyboardFocus.OnDemand : WlrKeyboardFocus.None)
            WlrLayershell.namespace: "dynamique-island"

            anchors { top: true; left: true; right: true; bottom: true }

            mask: monFullscreen ? hiddenRegion : (modal ? fullRegion : (Flags.autoHide ? (pill.revealSession || pill.transientLive ? revealPillRegion : (pill.expanded ? pillRegion : revealRegion)) : pillRegion))
            Region { id: hiddenRegion }

            /**
             * The only input left alive while the pill is auto-hidden: a thin
             * top-centre edge strip the pointer can always find. Hovering it
             * slides the pill back in, whether it is resting on a focused
             * monitor or retracted off a non-focused one. Kept to a few pixels
             * so the pill only ever appears when the cursor actually touches the
             * screen edge — passing through the top area deeper down triggers
             * nothing, and (because the strip doubles as the reveal input mask)
             * no invisible click-blocking band lingers below the visible pill.
             */
            Region {
                id: revealRegion
                readonly property real revealW: pill.stripBar ? Math.max(420 * pill.s, pill.stripFaceW) : 420 * pill.s
                readonly property real revealH: 10 * pill.s
                x: Math.max(0, overlay.width / 2 - revealW / 2)
                y: overlay.atBottom ? overlay.height - revealH : 0
                width: revealW
                height: revealH

                // Capsule OSD affichée : elle se règle à la souris.
                Region { item: osdPopup.active ? osdPopup : null }
                Region { item: sideLevel.active ? sideLevel : null }

                // Bulles d'activité (mise à jour système, homelab, téléchargements…) restées affichées pendant le repli : leur survol les déplie sans faire sortir l'île.
                Region {
                    readonly property var it: pill.keepItems[0]
                    readonly property bool on: it && it.shown && it.opacity > 0.05
                    x: on ? pill.x + it.x : 0
                    y: on ? pill.y + it.y : 0
                    width: on ? it.width : 0
                    height: on ? it.inputH : 0
                }
                Region {
                    readonly property var it: pill.keepItems[1]
                    readonly property bool on: it && it.shown && it.opacity > 0.05
                    x: on ? pill.x + it.x : 0
                    y: on ? pill.y + it.y : 0
                    width: on ? it.width : 0
                    height: on ? it.height : 0
                }
                Region {
                    readonly property var it: pill.keepItems[2]
                    readonly property bool on: it && it.shown && it.opacity > 0.05
                    x: on ? pill.x + it.x : 0
                    y: on ? pill.y + it.y : 0
                    width: on ? it.width : 0
                    height: on ? it.height : 0
                }
                Region {
                    readonly property var it: pill.keepItems[3]
                    readonly property bool on: it && it.shown && it.opacity > 0.05
                    x: on ? pill.x + it.x : 0
                    y: on ? pill.y + it.y : 0
                    width: on ? it.width : 0
                    height: on ? it.height : 0
                }
                Region {
                    readonly property var it: pill.keepItems[4]
                    readonly property bool on: it && it.shown && it.opacity > 0.05
                    x: on ? pill.x + it.x : 0
                    y: on ? pill.y + it.y : 0
                    width: on ? it.width : 0
                    height: on ? it.height : 0
                }
                Region {
                    readonly property var it: pill.keepItems[5]
                    readonly property bool on: it && it.shown && it.opacity > 0.05
                    x: on ? pill.x + it.x : 0
                    y: on ? pill.y + it.y : 0
                    width: on ? it.width : 0
                    height: on ? it.height : 0
                }
                // Carte du transfert Jellysync dépliée depuis la capsule (île repliée) : elle reste atteignable à la souris, sinon elle se refermait dès qu'elle s'ouvrait.
                Region {
                    readonly property var it: pill.jellyCardItem
                    readonly property bool on: it && it.opacity > 0.01
                    x: on ? pill.x + it.x : 0
                    y: on ? pill.y + it.y : 0
                    width: on ? it.width : 0
                    height: on ? it.height : 0
                }
                // Débit Internet resté affiché pendant le repli : il garde sa zone de survol (carte VPN).
                Region {
                    readonly property var it: pill.netSpeedItem
                    readonly property bool on: it && it.shown && !Flags.netAutoHide
                    x: on ? pill.x + it.x : 0
                    // La bulle annule le décalage du repli : sa place à l'écran est celle de la pilule dépliée (pas de décalage à ajouter).
                    y: on ? pill.y + it.y : 0
                    width: on ? it.width : 0
                    height: on ? it.height : 0
                }
            }
            Region {
                id: pillRegion
                readonly property real baseW: Math.max(pill.width, pill.targetW)
                x: pill.x + (pill.width - baseW) / 2 - pill.inputPadLeft
                // En bas, les cartes qui s'ouvrent « sous » la pilule s'ouvrent au-dessus : le masque monte d'autant.
                y: pill.y - (overlay.atBottom ? pill.inputPadBottom : 0)
                width: baseW + pill.inputPadRight + pill.inputPadLeft
                height: Math.max(pill.height, pill.targetH) + pill.inputPadBottom
                // Débit Internet au coin de l'écran : hors de la chaîne, zone à part.
                Region {
                    readonly property var it: pill.netSpeedItem
                    x: it && it.shown ? pill.x + it.x : 0
                    y: it && it.shown ? pill.y + it.y : 0
                    width: it && it.shown ? it.width : 0
                    height: it && it.shown ? it.inputH : 0
                }

                // Bulle Jellysync (anneau) en haut à droite : survol / clic.
                Region {
                    readonly property var it: pill.jellyBubbleItem
                    x: it && it.shown ? pill.x + it.x - 20 * pill.s : 0
                    y: it && it.shown ? pill.y + it.y - 20 * pill.s : 0
                    width: it && it.shown ? it.width + 40 * pill.s : 0
                    height: it && it.shown ? it.height + 40 * pill.s : 0
                }
                // Carte du transfert Jellyfin (ouverte) : hors du corps du pill depuis qu'elle part du coin droit.
                Region {
                    readonly property var it: pill.jellyCardItem
                    x: it && it.opacity > 0.01 ? pill.x + it.x : 0
                    y: it && it.opacity > 0.01 ? pill.y + it.y : 0
                    width: it && it.opacity > 0.01 ? it.width : 0
                    height: it && it.opacity > 0.01 ? it.height : 0
                }
                // Débit Jellyfin tout à droite (Bande comprise) : survol = carte du transfert.
                Region {
                    readonly property var it: pill.jellyInfoItem
                    x: it && it.shown ? pill.x + it.x : 0
                    y: it && it.shown ? pill.y + it.y : 0
                    width: it && it.shown ? it.width : 0
                    height: it && it.shown ? it.height : 0
                }

                // Capsule OSD affichée : elle se règle à la souris.
                Region { item: osdPopup.active ? osdPopup : null }
                Region { item: sideLevel.active ? sideLevel : null }
            }

            /**
             * Mask while the pill is being pulled in from the reveal strip. The
             * plain pillRegion alone would flicker: it follows the pill's morphing
             * geometry, so a cursor waiting in the strip below the still-growing
             * pill slips out of the mask, drops the hover, and re-triggers the
             * reveal in a loop. Unioning the fixed strip keeps the cursor covered
             * for the whole pull-in; the pill part grows to catch it on the way up.
             */
            Region {
                id: revealPillRegion
                x: revealRegion.x
                y: revealRegion.y
                width: revealRegion.width
                height: revealRegion.height

                Region {
                    x: pillRegion.x
                    y: pillRegion.y
                    width: pillRegion.width
                    height: pillRegion.height
                }

                // Capsule OSD affichée : elle se règle à la souris.
                Region { item: osdPopup.active ? osdPopup : null }
                Region { item: sideLevel.active ? sideLevel : null }
            }
            Region {
                id: fullRegion
                width: overlay.width
                height: overlay.height
            }

            MouseArea {
                anchors.fill: parent
                enabled: overlay.modal
                acceptedButtons: Qt.AllButtons
                onPressed: (mouse) => {
                    if (pill.quickChoosing) {
                        ScreenRec.quickChoosing = false;
                    } else if (overlay.battAlertShown) {
                        var ba = battAlert.mapToItem(overlay.contentItem, 0, 0);
                        var inBattAlert = mouse.x >= ba.x && mouse.x <= ba.x + battAlert.width
                            && mouse.y >= ba.y && mouse.y <= ba.y + battAlert.height;
                        if (!inBattAlert)
                            root.battAlertDismissed = true;
                    } else if (overlay.netTestShown) {
                        var nt = netTestCard.mapToItem(overlay.contentItem, 0, 0);
                        var inNetTest = mouse.x >= nt.x && mouse.x <= nt.x + netTestCard.width
                            && mouse.y >= nt.y && mouse.y <= nt.y + netTestCard.height;
                        if (!inNetTest)
                            root.closeNetTest();
                    } else if (overlay.overviewShown) {
                        var ov = overviewCard.mapToItem(overlay.contentItem, 0, 0);
                        var inOverview = mouse.x >= ov.x && mouse.x <= ov.x + overviewCard.width
                            && mouse.y >= ov.y && mouse.y <= ov.y + overviewCard.height;
                        if (!inOverview)
                            root.closeOverview();
                    } else if (!overlay.surfaceOpen && pill.wifiCardOpen) {
                        /** Carte wifi ouverte (vue de base ou sous-vue) : un
                         *  clic hors de la carte la referme. En sous-vue, un
                         *  premier clic dehors revient d'abord à la carte
                         *  normale (comme avant) ; en vue de base, un clic
                         *  dehors — et hors de la bulle qui l'a ouverte — la
                         *  ferme pour de bon, même si elle avait été forcée
                         *  ouverte (Mod+Alt+N). */
                        var c = pill.wifiCardItem.mapToItem(overlay.contentItem, 0, 0);
                        var inCard = mouse.x >= c.x && mouse.x <= c.x + pill.wifiCardItem.width
                            && mouse.y >= c.y && mouse.y <= c.y + pill.wifiCardItem.height;
                        if (!inCard && pill.wifiSideItem && pill.wifiSideItem.visible) {
                            var sc = pill.wifiSideItem.mapToItem(overlay.contentItem, 0, 0);
                            inCard = mouse.x >= sc.x && mouse.x <= sc.x + pill.wifiSideItem.width
                                && mouse.y >= sc.y && mouse.y <= sc.y + pill.wifiSideItem.height;
                        }
                        if (!inCard) {
                            if (pill.wifiCardView !== "") {
                                pill.setWifiCardView("");
                            } else {
                                var b = pill.wifiBubbleItem.mapToItem(overlay.contentItem, 0, 0);
                                var inBubble = mouse.x >= b.x && mouse.x <= b.x + pill.wifiBubbleItem.width
                                    && mouse.y >= b.y && mouse.y <= b.y + pill.wifiBubbleItem.height;
                                if (!inBubble) {
                                    /** root.wifiCardMon plutôt que pill.wifiCardForced
                                     *  directement : wifiCardForced est un binding
                                     *  (voir Pill { wifiCardForced: root.wifiCardMon
                                     *  === ... }) — l'écraser ici le cassait pour de
                                     *  bon (QML détache le binding dès qu'on assigne
                                     *  la propriété à la main), donc Mod+Alt+N ne
                                     *  rouvrait/refermait plus jamais après un premier
                                     *  clic dehors : c'était le bug "carte parfois
                                     *  impossible à fermer". Repasser par la source
                                     *  laisse le binding vivant. */
                                    root.wifiCardMon = "";
                                    pill.wifiCardOpen = false;
                                }
                            }
                        }
                    } else if (pill.archMenuHere && !overlay.surfaceOpen) {
                        // Menu Arch : l'île est la carte ; un clic hors d'elle la referme (l'action lancée continue).
                        var inArch = mouse.x >= pillRegion.x && mouse.x <= pillRegion.x + pillRegion.width
                            && mouse.y >= pillRegion.y && mouse.y <= pillRegion.y + pillRegion.height;
                        if (!inArch)
                            ArchMenu.hide();
                    } else if (overlay.surfaceOpen) {
                        var inside = mouse.x >= pillRegion.x && mouse.x <= pillRegion.x + pillRegion.width
                            && mouse.y >= pillRegion.y && mouse.y <= pillRegion.y + pillRegion.height;
                        if (!inside)
                            root.close();
                        else if (mouse.y <= pillRegion.y + 40 * pill.s)
                            pill.surfaceBack();
                    } else {
                        pill.pinned = false;
                        root.peekMon = "";
                    }
                }
            }

            Connections {
                target: Flags
                function onAutoHideChanged() {
                    if (!Flags.autoHide) {
                        pill.revealSession = false;
                        pill.hovered = false;
                        pill.hoverLatch = false;
                    } else {
                        pill.pinned = false;
                    }
                }
            }

            FocusScope {
                id: focusScope
                anchors.fill: parent
                focus: overlay.surfaceOpen || pill.quickChoosing || overlay.netTestShown || overlay.overviewShown

                HoverHandler {
                    id: pillHoverHandler
                    enabled: !overlay.surfaceOpen && !pill.pinned
                }

                /**
                 * La bulle/carte wifi vivent hors du corps du pill lui-même
                 * (au-delà du bord droit / suspendues en dessous) mais le
                 * masque d'entrée étendu les couvre quand même, donc y entrer
                 * depuis l'extérieur bascule aussi pillHoverHandler.hovered à
                 * vrai — sans cette exclusion, le pill lui-même gonflerait en
                 * mode "hover" à chaque fois que le pointeur atterrit sur la
                 * bulle ou sa carte, pas seulement quand il est vraiment sur
                 * le corps du pill.
                 *
                 * Un test uniquement sur X ("tout ce qui est à droite du bord
                 * du pill") vivait ici auparavant, en supposant que la carte
                 * ne s'étendait jamais que vers la droite depuis la bulle.
                 * Faux : la carte est ancrée par son bord DROIT à la bulle
                 * (x: bubble.x + bubble.width - card.width) et est bien plus
                 * large que l'écart de la bulle elle-même, donc l'essentiel se
                 * retrouve EN DESSOUS et À GAUCHE du pill — du côté "c'est le
                 * pill" du test sur X seul. Déplacer la souris entre les
                 * tuiles de la carte redéclenchait donc sans cesse le
                 * hover-latch du pill.
                 *
                 * Ceci vérifie à la place les rectangles réels de la bulle et
                 * de la carte (ouverte), réunis, calculés comme pill.x/y +
                 * le x/y propre de l'élément plutôt que via mapFromItem :
                 * wifiBubble et wifiCard sont tous deux enfants directs de
                 * pill, et pill est un enfant direct de focusScope, donc une
                 * simple addition tombe déjà dans le même repère de
                 * coordonnées que hoverPos — aucun appel de méthode, aucun
                 * second signal de détection à faire coïncider.
                 */
                readonly property point hoverPos: pillHoverHandler.point.position
                function insideItem(item, extraX, extraY) {
                    if (!item)
                        return false;
                    const x0 = pill.x + item.x - (extraX || 0);
                    const y0 = pill.y + item.y - (extraY || 0);
                    const x1 = x0 + item.width + 2 * (extraX || 0);
                    const y1 = y0 + item.height + 2 * (extraY || 0);
                    return hoverPos.x >= x0 && hoverPos.x <= x1 && hoverPos.y >= y0 && hoverPos.y <= y1;
                }
                readonly property bool overWifiZone: pillHoverHandler.hovered && (
                    (pill.wifiBubbleItem && pill.wifiBubbleItem.shown && insideItem(pill.wifiBubbleItem, pill.bubGap, pill.bubGap))
                    || (pill.wifiCardItem && pill.wifiCardItem.opacity > 0.01 && insideItem(pill.wifiCardItem, 0, 0))
                    || (pill.wifiSideItem && pill.wifiSideItem.visible && insideItem(pill.wifiSideItem, 0, 0)))
                /** Même raisonnement que overWifiZone, miroir à gauche pour
                 *  la bulle/carte média. */
                readonly property bool overMediaZone: pillHoverHandler.hovered && (
                    (pill.mediaBubbleItem && pill.mediaBubbleItem.shown && insideItem(pill.mediaBubbleItem, pill.bubGap, pill.bubGap))
                    || (pill.mediaCardItem && pill.mediaCardItem.opacity > 0.01 && insideItem(pill.mediaCardItem, 0, 0)))
                /** Même chose pour la bulle/carte transfert Jellyfin, qui
                 *  vit aussi à gauche mais indépendamment de mediaBubble
                 *  (voir jellyBubble.x, sa position varie selon que
                 *  mediaBubble est visible ou non). */
                readonly property bool overJellyZone: pillHoverHandler.hovered && (
                    (pill.jellyBubbleItem && pill.jellyBubbleItem.shown && insideItem(pill.jellyBubbleItem, 20 * pill.s, 20 * pill.s))
                    || (pill.jellyInfoItem && pill.jellyInfoItem.shown && insideItem(pill.jellyInfoItem, 6 * pill.s, 6 * pill.s))
                    || (pill.jellyCardItem && pill.jellyCardItem.opacity > 0.01 && insideItem(pill.jellyCardItem, 0, 0)))
                /** Curseur sur le pill LUI-MÊME (marge de 8 px). Le masque d'entrée
                 *  est un grand rectangle (pill + cartes ouvertes + bulles) : avant,
                 *  être n'importe où dedans — par ex. sous le pill à côté de la carte
                 *  wifi — comptait comme « pill survolé ». Le pill gonflait, la bulle
                 *  wifi (accrochée à son bord) et la carte se décalaient, le curseur
                 *  changeait de zone, le pill dégonflait… : boucle, carte wifi,
                 *  île et bulle média qui « bougeaient » sans arrêt. */
                readonly property bool overPillBody: pillHoverHandler.hovered
                    && hoverPos.x >= pill.x - 8 && hoverPos.x <= pill.x + pill.width + 8
                    && hoverPos.y >= pill.y - 8 && hoverPos.y <= pill.y + pill.height + 8
                function syncPillHovered() {
                    if (!pillHoverHandler.enabled)
                        return;
                    pill.hovered = overPillBody && !overWifiZone && !overMediaZone && !overJellyZone;
                }
                Connections {
                    target: pillHoverHandler
                    function onHoveredChanged() { focusScope.syncPillHovered(); }
                }
                onOverPillBodyChanged: syncPillHovered()
                onOverWifiZoneChanged: syncPillHovered()
                onOverMediaZoneChanged: syncPillHovered()
                onOverJellyZoneChanged: syncPillHovered()
                Keys.onEscapePressed: {
                    if (pill.wallpaperMenuOpen) {
                        pill.wallpaperMenuClose();
                    } else if (pill.quickChoosing) {
                        ScreenRec.quickChoosing = false;
                    } else if (overlay.battAlertShown) {
                        root.battAlertDismissed = true;
                    } else if (overlay.netTestShown) {
                        root.closeNetTest();
                    } else if (overlay.overviewShown) {
                        root.closeOverview();
                    } else if (!overlay.surfaceOpen && pill.wifiCardView !== "") {
                        pill.subViewBack();
                    } else if (pill.archMenuHere && !overlay.surfaceOpen) {
                        ArchMenu.hide();
                    } else {
                        root.close();
                    }
                }
                Keys.onUpPressed: (e) => {
                    if (pill.wallpaperMenuOpen) { pill.wallpaperMenuMove(-1); e.accepted = true; }
                    else e.accepted = pill.mixerStep(1) || pill.recorderStep(5) || pill.settingsMove(-1);
                }
                Keys.onDownPressed: (e) => {
                    if (pill.wallpaperMenuOpen) { pill.wallpaperMenuMove(1); e.accepted = true; }
                    else e.accepted = pill.mixerStep(-1) || pill.recorderStep(-5) || pill.settingsMove(1);
                }
                Keys.onLeftPressed: (e) => {
                    if (pill.wallpaperMenuOpen) { e.accepted = true; }
                    else if (pill.mixerOpen) { pill.mixerFocusMove(-1); e.accepted = true; }
                    else if (pill.wallpaperOpen) { pill.wallpaperMove(-1); e.accepted = true; }
                    else if (pill.powerOpen) { pill.powerMove(-1); e.accepted = true; }
                    else if (pill.recorderOpen) { e.accepted = pill.recorderStep(-5); }
                    else if (pill.settingsLike || pill.subSettingsLike) { pill.settingsAdjust(-1); e.accepted = true; }
                }
                Keys.onRightPressed: (e) => {
                    if (pill.wallpaperMenuOpen) { e.accepted = true; }
                    else if (pill.mixerOpen) { pill.mixerFocusMove(1); e.accepted = true; }
                    else if (pill.wallpaperOpen) { pill.wallpaperMove(1); e.accepted = true; }
                    else if (pill.powerOpen) { pill.powerMove(1); e.accepted = true; }
                    else if (pill.recorderOpen) { e.accepted = pill.recorderStep(5); }
                    else if (pill.settingsLike || pill.subSettingsLike) { pill.settingsAdjust(1); e.accepted = true; }
                }

                /**
                 * Return/Enter/Space: the wallpaper strip applies its focused
                 * thumb on every press; the power surface fires a safe tile on
                 * the first press and, for a destructive tile, holds the heat
                 * fill across autorepeat presses (drained on release). Autorepeat
                 * is swallowed for everything else so a held key never re-fires.
                 */
                Keys.onPressed: (e) => {
                    // Vue d'ensemble ouverte : 1-9 saute direct au bureau
                    // correspondant (même numérotation que les touches
                    // principales), sans avoir à cliquer une vignette.
                    if (overlay.overviewSurface && e.key >= Qt.Key_1 && e.key <= Qt.Key_9) {
                        var wsNum = e.key - Qt.Key_0;
                        Hyprland.dispatch("hl.dsp.focus({ workspace = " + wsNum + " })");
                        root.closeOverview();
                        e.accepted = true;
                        return;
                    }
                    /**
                     * Vue d'ensemble : flèches/Entrée/Suppr pour naviguer au
                     * clavier entre les vignettes. PAS géré dans
                     * WorkspaceOverview.qml lui-même (focus:true posé là-bas
                     * ne fait jamais gagner l'activeFocus — vérifié
                     * empiriquement : focusScope.forceActiveFocus() ne
                     * délègue qu'à focusScope lui-même ici, jamais à un item
                     * chargé dynamiquement par le Loader) — même mécanisme
                     * que le raccourci 1-9 juste au-dessus, qui marche
                     * précisément parce qu'il vit ici et pas dans l'item
                     * chargé. overviewLoader.item expose selectedIndex/
                     * allTiles/moveSelection/activateSelected/closeSelectedTile.
                     */
                    if (overlay.overviewSurface && pill.surfaceItem("overview")) {
                        var ov = pill.surfaceItem("overview").ov;
                        if (e.key === Qt.Key_Right) { ov.moveSelection(1, 0); e.accepted = true; return; }
                        if (e.key === Qt.Key_Left) { ov.moveSelection(-1, 0); e.accepted = true; return; }
                        if (e.key === Qt.Key_Down) { ov.moveSelection(0, 1); e.accepted = true; return; }
                        if (e.key === Qt.Key_Up) { ov.moveSelection(0, -1); e.accepted = true; return; }
                        if (e.key === Qt.Key_Return || e.key === Qt.Key_Enter) { ov.activateSelected(); e.accepted = true; return; }
                        if (e.key === Qt.Key_Delete) { ov.closeSelectedTile(); e.accepted = true; return; }
                    }
                    if (pill.wallpaperMenuOpen) {
                        if (e.key === Qt.Key_Return || e.key === Qt.Key_Enter || e.key === Qt.Key_Space) {
                            if (!e.isAutoRepeat) pill.wallpaperMenuPick();
                            e.accepted = true;
                        } else if (e.text.length === 1) {
                            e.accepted = true;
                        }
                        return;
                    }
                    if (pill.wallpaperOpen && !pill.wallpaperSearching
                        && e.text.length === 1 && e.text > " ") {
                        pill.wallpaperType(e.text);
                        e.accepted = true;
                        return;
                    }
                    if (e.key !== Qt.Key_Return && e.key !== Qt.Key_Enter && e.key !== Qt.Key_Space)
                        return;
                    if (pill.wallpaperOpen) {
                        if (!e.isAutoRepeat) pill.wallpaperActivate();
                        e.accepted = true;
                    } else if (pill.powerOpen) {
                        if (!e.isAutoRepeat) pill.powerPress();
                        e.accepted = true;
                    } else if (pill.settingsLike || pill.subSettingsLike) {
                        if (!e.isAutoRepeat) pill.settingsActivate();
                        e.accepted = true;
                    }
                }
                Keys.onReleased: (e) => {
                    if (e.isAutoRepeat)
                        return;
                    if ((e.key === Qt.Key_Return || e.key === Qt.Key_Enter || e.key === Qt.Key_Space)
                        && pill.powerOpen) {
                        pill.powerRelease();
                        e.accepted = true;
                    }
                }

                /**
                 * Drag-and-drop gateway for the auto-hidden pill. The reveal
                 * strip keeps its input while the pill is retracted, but drops
                 * are routed to drop targets, not to the passive HoverHandler
                 * that opens the strip — so a hidden pill would never see a
                 * dragged file. This target shadows the strip's geometry, pulls
                 * the pill in on drag enter and hands the drop to the same
                 * install flow as the resting pill. Sits below the pill in the
                 * scene so drops on the visible pill itself keep winning.
                 */
                DropArea {
                    id: stripDrop
                    width: pill.stripBar ? Math.max(420 * overlay.s, pill.width) : 420 * overlay.s
                    height: 8 * overlay.s
                    anchors.horizontalCenter: parent.horizontalCenter
                    anchors.top: overlay.atBottom ? undefined : parent.top
                    anchors.bottom: overlay.atBottom ? parent.bottom : undefined
                    enabled: Flags.autoHide && !pill.surfaceOpen && !pill.quickChoosing
                        && !pill.quickCounting
                    visible: enabled
                    keys: ["text/uri-list"]
                    onEntered: (drag) => {
                        drag.acceptProposedAction();
                        pill.revealSession = true;
                        pill.dropEntered(drag.urls);
                    }
                    onExited: {
                        pill.dropExited();
                        pill.revealSession = false;
                    }
                    onDropped: (drop) => {
                        drop.acceptProposedAction();
                        pill.dropDropped(drop.urls);
                        pill.revealSession = false;
                    }
                }

                // Mascotte : sous l'île (ou dessus si l'île est en bas), dessinée avant elle pour sortir de derrière
                Mascot {
                    s: overlay.s
                    atBottom: overlay.atBottom
                    // Cachée dans l'île pendant sa promenade sur une fenêtre de cet écran (MascotWalker)
                    allowed: overlay.mascotRestOk && MascotWatch.walkScreens[overlay.modelData.name] !== true
                    anchors.horizontalCenter: pill.horizontalCenter
                    anchors.top: overlay.atBottom ? undefined : pill.bottom
                    anchors.bottom: overlay.atBottom ? pill.top : undefined
                    anchors.topMargin: -9 * overlay.s
                    anchors.bottomMargin: -9 * overlay.s
                }

                Pill {
                    id: pill
                    anchors.top: overlay.atBottom ? undefined : parent.top
                    anchors.bottom: overlay.atBottom ? parent.bottom : undefined
                    anchors.topMargin: pill.stripBar ? 0 : overlay.topGap
                    anchors.bottomMargin: pill.stripBar ? 0 : overlay.topGap
                    // anchors.horizontalCenter: parent.horizontalCenter etait
                    // instable ici : avec un PanelWindow dont la taille depend
                    // du contenu (la pilule grandit avec les surfaces), le
                    // parent.width se figeait parfois a 0 au moment ou
                    // l'ancrage se resolvait, gonflant toute la mise a
                    // l'echelle (`pill.s` etant derivee de cette largeur plus
                    // bas). Meme classe de bug rencontree et corrigee sur
                    // notre propre bar Quickshell : position explicite basee
                    // sur la largeur reelle de l'ecran plutot que sur
                    // l'ancrage.
                    x: Math.round(((overlay.screen ? overlay.screen.width : parent.width) - width) / 2)

                    Behavior on anchors.topMargin {
                        NumberAnimation {
                            duration: Motion.morph
                            easing.type: Motion.easeMorph
                            easing.bezierCurve: Motion.morphCurve
                        }
                    }
                    Behavior on anchors.bottomMargin {
                        NumberAnimation {
                            duration: Motion.morph
                            easing.type: Motion.easeMorph
                            easing.bezierCurve: Motion.morphCurve
                        }
                    }
                    s: overlay.s
                    screenName: overlay.modelData.name
                    barWindow: overlay
                    surface: overlay.surface
                    dragging: root.gestureDragging && root.gestureMon === overlay.modelData.name
                    dragP: root.gestureMon === overlay.modelData.name ? root.gestureP : -1
                    forcePinned: root.peekMon === overlay.modelData.name
                    fullscreenMon: overlay.monFullscreen
                    wifiCardForced: root.wifiCardMon === overlay.modelData.name
                    wifiCardViewReq: root.wifiCardMon === overlay.modelData.name ? root.wifiCardViewReq : ""
                    jellyOffer: root.jellyOfferMon === overlay.modelData.name ? root.jellyOfferFiles : []

                    opacity: (overlay.monFullscreen && !pill.fullscreenAllowed) ? 0 : (osdPopup.shown && !pill.osdSoft ? 0 : 1)
                    osdShown: osdPopup.shown
                    Behavior on opacity {
                        enabled: !osdPopup.swap
                        NumberAnimation {
                            // Capsule OSD (bureau, volume…) qui apparaît : l'île s'efface
                            // tout de suite, sinon on voit l'heure derrière la capsule
                            // pendant leur chevauchement. Retour en douceur ensuite.
                            duration: Motion.morph
                            easing.type: Motion.easeMorph
                            easing.bezierCurve: Motion.morphCurve
                        }
                    }
                    // Décalage du repli, aussi transmis à la pilule : le débit Internet peut s'en dégager (toujours visible).
                    hideShift: hideTr.y
                    hideScale: hideSc.xScale
                    // Effet Dynamic Island : au masquage, la pilule rétrécit en petite capsule collée au bord (au lieu de glisser dehors),
                    // et à l'affichage elle se redéploie avec un petit rebond. En plein écran, tout se cache comme avant.
                    transform: [
                        Scale {
                            id: hideSc
                            origin.x: pill.width / 2
                            origin.y: overlay.atBottom ? pill.height : 0
                            xScale: (pill.hidden && !(overlay.monFullscreen && !pill.fullscreenAllowed)) ? 0.5 : 1
                            yScale: xScale
                            Behavior on xScale {
                                NumberAnimation {
                                    duration: pill.hidden ? 340 : 560
                                    easing.type: pill.hidden ? Easing.InOutCubic : Easing.OutBack
                                    easing.overshoot: 1.9
                                }
                            }
                        },
                        Translate {
                            id: hideTr
                            // Replié : la capsule (pilule réduite de moitié) garde ses 6 derniers pixels visibles au bord ; en plein écran, tout se cache.
                            y: (overlay.monFullscreen && !pill.fullscreenAllowed) ? (overlay.atBottom ? 1 : -1) * (pill.height + overlay.topGap)
                                : (pill.hidden ? (overlay.atBottom ? 1 : -1) * (pill.height * 0.5 + (pill.stripBar ? 0 : overlay.topGap) - 6 * overlay.s) : 0)
                            Behavior on y {
                                NumberAnimation {
                                    duration: pill.hidden ? 340 : 560
                                    easing.type: pill.hidden ? Easing.InOutCubic : Easing.OutBack
                                    easing.overshoot: 1.3
                                }
                            }
                        }
                    ]

                    onRequestSurface: (name) => root.toggleSurface(overlay.modelData.name, name)
                    onRequestNetTestCard: root.toggleNetTest(overlay.modelData.name)
                    onRequestClose: root.close()
                }

                OsdPopup {
                    id: osdPopup
                    // Recouvre toute la pilule (au moins sa taille) : même si
                    // l'effacement de l'île rate (bug récurrent : l'heure
                    // visible derrière la pastille des bureaux), rien ne dépasse.
                    // Taille de la pilule de repos (même largeur, même hauteur, quelle que soit l'échelle de l'écran).
                    coverW: pill.restSize.width
                    coverH: pill.restSize.height
                    anchors.top: overlay.atBottom ? undefined : parent.top
                    anchors.bottom: overlay.atBottom ? parent.bottom : undefined
                    anchors.topMargin: pill.stripBar ? 0 : overlay.topGap
                    anchors.bottomMargin: pill.stripBar ? 0 : overlay.topGap
                    anchors.horizontalCenter: parent.horizontalCenter
                    s: overlay.s
                    screenName: overlay.modelData.name
                    expanded: pill.expanded
                    topFlat: pill.stripBar ? 1 : 0
                    notch: pill.stripBar
                    restRadius: pill.restCorner
                    /** Carte wifi ouverte : ses curseurs luminosité/volume
                     *  montrent déjà la valeur, pas de capsule OSD au centre
                     *  par-dessus. */
                    suppressed: overlay.surfaceOpen || pill.held || pill.quickChoosing
                        || pill.quickCounting || (pill.toastActive && (Notifs.toastCritical || BackupUsb.confirmPending))
                        || pill.wifiCardOpen || overlay.battAlertShown
                    sideHover: sideLevel.hovered
                }

                SideLevel {
                    id: sideLevel
                    core: osdPopup.core
                    active: osdPopup.sideActive
                    s: overlay.s
                    y: Math.round((overlay.height - height) / 2)
                }

                /**
                 * Batterie critique (voir root.battCheck, seuils 15/10/5/3%) :
                 * carte centrée persistante —
                 * remplace les anciens toasts (qui pouvaient disparaître avant
                 * d'être vus) et le rappel qui se répétait toutes les 10min.
                 * Reste affichée tant que le niveau tient, se referme au clic
                 * dehors/Échap/croix, et réapparaît au prochain seuil franchi
                 * même si celui d'avant a été fermé.
                 */
                Rectangle {
                    id: battAlert
                    anchors.centerIn: parent
                    visible: opacity > 0.01
                    opacity: overlay.battAlertShown ? 1 : 0
                    scale: overlay.battAlertShown ? 1 : 0.94
                    width: 300 * pill.s
                    height: battAlertContent.implicitHeight + 26 * pill.s
                    radius: Ui.shape(22) * pill.s
                    border.width: 1.5
                    border.color: Ui.liquid ? "transparent" : "black"
                    GlassRim {}
                    gradient: Gradient {
                        GradientStop { position: 0.0; color: Ui.liquid ? Ui.cardGlassTop : Ui.fillTop }
                        GradientStop { position: 1.0; color: Ui.liquid ? Ui.cardGlassBot : Ui.fillBot }
                    }
                    Behavior on opacity { NumberAnimation { duration: Motion.fast } }
                    Behavior on scale { NumberAnimation { duration: Motion.fast; easing.type: Motion.easeStandard } }

                    Item {
                        anchors.top: parent.top
                        anchors.right: parent.right
                        anchors.margins: 10 * pill.s
                        width: 20 * pill.s
                        height: 20 * pill.s
                        z: 1

                        GlyphIcon {
                            anchors.fill: parent
                            name: "close"
                            color: battAlertCloseArea.containsMouse ? Theme.cream : Theme.faint
                            stroke: 1.8
                        }
                        MouseArea {
                            id: battAlertCloseArea
                            anchors.fill: parent
                            anchors.margins: -6 * pill.s
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: root.battAlertDismissed = true
                        }
                    }

                    Column {
                        id: battAlertContent
                        anchors.left: parent.left
                        anchors.right: parent.right
                        anchors.top: parent.top
                        anchors.margins: 18 * pill.s
                        spacing: 12 * pill.s

                        Rectangle {
                            anchors.horizontalCenter: parent.horizontalCenter
                            width: 40 * pill.s
                            height: 40 * pill.s
                            radius: width / 2
                            color: Qt.alpha(Theme.vermLit, 0.18)

                            GlyphIcon {
                                anchors.centerIn: parent
                                width: 20 * pill.s
                                height: 20 * pill.s
                                name: "bolt"
                                color: Theme.vermLit
                                stroke: 1.8
                            }
                        }

                        Text {
                            width: parent.width
                            horizontalAlignment: Text.AlignHCenter
                            text: "Batterie critique"
                            color: Theme.cream
                            font.family: Theme.font
                            font.pixelSize: 13 * pill.s
                            font.weight: Font.DemiBold
                        }
                        Text {
                            width: parent.width
                            horizontalAlignment: Text.AlignHCenter
                            wrapMode: Text.WordWrap
                            text: Battery.pct + "% restant — branche le chargeur."
                            color: Theme.subtle
                            font.family: Theme.font
                            font.pixelSize: 10.5 * pill.s
                            lineHeight: 1.3
                        }
                    }
                }

                /**
                 * Carte de test de débit (NetTestCard.qml) : centrée comme
                 * battAlert ci-dessus mais à taille fixe demandée
                 * explicitement (900x600, même gabarit que Signal en
                 * scratchpad) plutôt que dimensionnée à son contenu. Chargée
                 * à la demande (contrairement aux deux cartes ci-dessus, de
                 * simples Rectangle toujours vivants) puisqu'elle porte ses
                 * propres process ping/speedtest-cli.
                 */
                Rectangle {
                    id: netTestCard
                    anchors.centerIn: parent
                    visible: overlay.netTestShown
                    width: 900
                    height: 600
                    radius: 16 * pill.s
                    border.width: 1.5
                    border.color: Ui.liquid ? "transparent" : "black"
                    GlassRim {}
                    clip: true
                    gradient: Gradient {
                        GradientStop { position: 0.0; color: Ui.liquid ? Ui.cardGlassTop : Ui.fillTop }
                        GradientStop { position: 1.0; color: Ui.liquid ? Ui.cardGlassBot : Ui.fillBot }
                    }

                    Loader {
                        anchors.fill: parent
                        active: overlay.netTestShown
                        sourceComponent: NetTestCard {
                            s: pill.s
                            onRequestClose: root.closeNetTest()
                        }
                    }
                }

                /**
                 * Vue d'ensemble des fenêtres par bureau (WorkspaceOverview.qml) :
                 * même traitement que netTestCard ci-dessus, mais plus grande
                 * (contenu défilant, nombre de bureaux/fenêtres variable) —
                 * chargée à la demande puisqu'elle porte des ScreencopyView
                 * (capture Wayland live par fenêtre).
                 */
                Rectangle {
                    id: overviewCard
                    // Sous l'île avec l'heure (elle s'ouvre avec la vue d'ensemble, voir toggleOverview).
                    anchors.horizontalCenter: parent.horizontalCenter
                    anchors.top: parent.top
                    anchors.topMargin: 76
                    visible: overlay.overviewShown
                    width: 880
                    // Hauteur dérivée du contenu réel (voir
                    // WorkspaceOverview.naturalHeight) plutôt que fixe : sans
                    // ça, replier la section scratchpads laissait un grand
                    // vide en bas de carte. 580 = plafond (comportement
                    // d'origine, au-delà ça défile normalement dans la
                    // Flickable) ; 200 = plancher pour ne jamais réduire à
                    // une fente illisible (aucune fenêtre ouverte, etc.).
                    height: Math.min(580, Math.max(200, overviewLoader.item ? overviewLoader.item.naturalHeight : 580))
                    Behavior on height { NumberAnimation { duration: Motion.fast; easing.type: Motion.easeStandard } }
                    radius: 16 * pill.s
                    border.width: 1.5
                    border.color: Ui.liquid ? "transparent" : "black"
                    GlassRim {}
                    clip: true
                    gradient: Gradient {
                        GradientStop { position: 0.0; color: Ui.liquid ? Ui.cardGlassTop : Ui.fillTop }
                        GradientStop { position: 1.0; color: Ui.liquid ? Ui.cardGlassBot : Ui.fillBot }
                    }

                    Loader {
                        id: overviewLoader
                        anchors.fill: parent
                        active: overlay.overviewShown
                        sourceComponent: WorkspaceOverview {
                            s: pill.s
                            onRequestClose: root.closeOverview()
                        }
                    }
                }
            }

            onSurfaceOpenChanged: if (surfaceOpen) focusScope.forceActiveFocus()
            onNetTestShownChanged: if (netTestShown) focusScope.forceActiveFocus()
            onOverviewShownChanged: if (overviewShown) focusScope.forceActiveFocus()

            Connections {
                target: pill
                function onQuickChoosingChanged() {
                    if (pill.quickChoosing)
                        focusScope.forceActiveFocus();
                }
                function onWallpaperSearchingChanged() {
                    if (!pill.wallpaperSearching && overlay.surfaceOpen)
                        focusScope.forceActiveFocus();
                }
                /** Sous-vue de la carte wifi : prend le clavier (Échap pour
                 *  revenir, mot de passe wifi à saisir) comme une surface. */
                function onWifiCardViewChanged() {
                    if (pill.wifiCardView !== "")
                        focusScope.forceActiveFocus();
                }
            }
        }
    }
}
