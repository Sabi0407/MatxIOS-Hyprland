import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import Quickshell.Hyprland
import "Singletons"
import "surfaces"
import "components"
import "ipc"

/**
 * Racine de l'île, chargée par shell.qml (LazyLoader, adresse file://) pour que Qt garde le QML compilé en cache disque :
 * voir shell.qml. C'était le contenu de shell.qml jusqu'au 25/12/2026 (ShellRoot devenu Scope, rien d'autre de changé).
 *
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
Scope {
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
        void PlugWatch.ready; // réaction au branchement (chargeur, casque, USB) dans l'île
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
        if (typeof fn !== "string" || !/^[a-zA-Z]\w*$/.test(fn) || typeof ileIpc.handler[fn] !== "function") {
            console.warn("[ipcEvent] fonction inconnue :", txt);
            return;
        }
        ileIpc.handler[fn].apply(ileIpc.handler, args);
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

    // Commandes `qs ipc call dynamique-island …` : voir ipc/IslandIpc.qml.
    IslandIpc { id: ileIpc; shell: root }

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

        IslandOverlay { shell: root }
    }
}
