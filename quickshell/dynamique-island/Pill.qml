pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Effects
import QtQuick.Shapes
import Quickshell
import Quickshell.Wayland
import Quickshell.Io
import Quickshell.Networking
import Quickshell.Bluetooth
import Quickshell.Hyprland
import Quickshell.Services.Pipewire
import Quickshell.Services.Mpris
import "Singletons"
import "components"
import "surfaces"

/**
 * The pill body. One element carries every state. Width/height driven by `state`
 * (rest, hover/pinned, mixer, calendar) with a no-overshoot easing so surfaces
 * grow out of the pill in place. Surfaces are stacked absolutely and cross-fade.
 *
 * Hover comes from a passive HoverHandler, pin from a passive TapHandler, so
 * neither swallows pointer events from the surfaces stacked above: workspace
 * dots, the clock target, tray icons and the mixer faders get their own clicks
 * and drags.
 */
Item {
    id: pill

    property real s: 1
    property string screenName: ""
    property var barWindow
    property string surface: ""

    /**
     * Tail retention: a closed surface keeps its object tree alive until its
     * own countdown elapses so a quick return is still instant. Every closed
     * surface is tracked by name in `closedAt` and swept independently, so
     * closing one never extends another's tail. When memory saver is on each
     * surface gets a tiered cooldown (heavy/thirsty surfaces evict sooner);
     * when off, closed surfaces stay resident for the whole session and only
     * the explicit `unloadAll` IPC drops them.
     */
    property string prevSurface: ""

    /**
     * Idle (ms) before a closed surface is unloaded, keyed by surface name,
     * scaled from the Flags.unloadSec base (`unloadS` here). The two heaviest
     * surfaces (wallpaper, mixer) keep the shortest tail; everything else gets
     * one 60s reset for quick re-toggles before it is reclaimed, so a session
     * that touched every surface returns near boot RSS within a couple of
     * minutes. Unlisted names fall through to that same short default.
     */
    readonly property real unloadS: (Flags.memorySaver ? Math.max(10, Flags.unloadSec) : 1e12)
    readonly property var unloadIdleMs: ({
        // heaviest, evict first
        wallpaper:   unloadS * 1000,
        // thirsty frequent fliers: one generous reset, then reclaim
        clipboard:   unloadS * 2 * 1000,
        recorder:    unloadS * 2 * 1000,
        calendar:    unloadS * 2 * 1000,
        // everything else: a single 60s reset for quick re-toggles, then reclaim
        default:     unloadS * 2 * 1000
    })

    /**
     * Every surface that has stopped being open, keyed by surface name, with
     * the epoch ms it closed. `surfaceItem` drops the entry when the surface
     * reopens (that *is* the "reset the clock and wait again" of the tail);
     * the sweep timer unloads each entry once its own tier has elapsed.
     */
    property var closedAt: ({})

    onSurfaceChanged: {
        if (pill.prevSurface.length > 0 && pill.prevSurface !== pill.surface)
            pill.scheduleUnload(pill.prevSurface);
        pill.prevSurface = pill.surface;
    }

    Component.onCompleted: Surfaces.register(pill)

    property bool hovered: false
    /**
     * True while a reveal interaction is in flight: the pointer touched the
     * reveal strip and is still over it or the collapsed pill it pulled in.
     * The strip sits in the input mask even when the pill is hidden, so this
     * persists across the strip -> pill transition until the pointer leaves,
     * keeping the mask covering both and the pill collapsed until it is
     * clicked.
     */
    property bool revealSession: false
    property bool pinned: false
    property bool forcePinned: false
    /** Fenetre en plein ecran sur ce moniteur (pose par shell.qml). Ile et
     *  bulles (wifi, media, jellyfin) s'effacent : seule une notification (ou
     *  l'alerte batterie) a le droit de se montrer par-dessus. */
    property bool fullscreenMon: false
    onFullscreenMonChanged: Notifs.setFullscreen(screenName, fullscreenMon)
    /** Exceptions où l'île reste visible en plein écran : toast, alerte batterie, demande d'authentification (YubiKey / mot de passe : sans elle, impossible de valider une action sans quitter le plein écran) et bandeau des fonds d'écran (Mod+W), pour changer de fond devant un mpv en plein écran. */
    readonly property bool fullscreenAllowed: toastActive || batteryAlertPct > 0 || authOpen || wallpaperOpen || dispositionOpen

    readonly property bool held: pinned || forcePinned
    readonly property bool mixerOpen: false  // surface Mixer supprimée
    readonly property bool calendarOpen: surface === "calendar"
    readonly property bool overviewOpen: surface === "overview"
    readonly property bool launcherOpen: surface === "launcher"
    readonly property bool clipboardOpen: surface === "clipboard"
    readonly property bool wallpaperOpen: surface === "wallpaper"
    readonly property bool powerOpen: surface === "power"
    /** Sélecteur de disposition des fenêtres (Super+Y). */
    readonly property bool dispositionOpen: surface === "disposition"
    readonly property bool weatherOpen: surface === "weather"
    readonly property bool jellyHistOpen: surface === "jellyhist"
    readonly property bool notifOpen: surface === "notif"
    readonly property bool wifiOpen: surface === "wifi"
    readonly property bool btOpen: surface === "bt"
    readonly property bool batteryOpen: surface === "battery"
    readonly property bool recorderOpen: surface === "recorder"
    readonly property bool sysmonOpen: surface === "sysmon"
    /** Carte lecture de la Bande (surface « media », reprise de ukishima). */
    readonly property bool mediaSurfOpen: surface === "media"
    readonly property bool updateOpen: surface === "update"
    /** Sauvegarde USB au centre de l'île (tuile « Sauvegarde USB » du panneau Homepage) ; avant, seule la carte Wi-Fi l'hébergeait. */
    /** Vues jusque-là réservées à la carte Wi-Fi, aussi disponibles au centre de l'île (ipc page "" <nom>). */
    readonly property bool apercuOpen: surface === "apercu"
    readonly property bool alertesOpen: surface === "alertes"
    readonly property bool raccourcisOpen: surface === "raccourcis"
    readonly property bool synchroOpen: surface === "synchro"
    readonly property bool disquesOpen: surface === "disques"
    readonly property bool settingsLike: updateOpen || apercuOpen || alertesOpen || raccourcisOpen || synchroOpen || disquesOpen
    // pickable (non-idle) et pas list : un lecteur MPRIS enregistre mais en
    // pause/sans titre (ex: un onglet Brave qui a fini) ne doit pas a lui
    // seul faire gonfler la pastille en survol comme s'il y avait un media.
    readonly property bool hasMedia: Players.pickable.length > 0
    /** Aucun lecteur MPRIS mais Jellyfin lit (vu par le serveur, voir JellyNow) : la bulle média, sa carte et son aperçu l'affichent aussi. */
    readonly property bool jellyOnly: !hasMedia && JellyNow.active
    /** Bloc notifications du centre de contrôle : hauteur naturelle de son contenu et hauteur max de sa case (posées par ccView, lues par ccNotifC). */
    property real ccNotifNatural: 0
    property real ccNotifMaxPx: 190

    /**
     * Version amortie de hasMedia, pour mediaBubble uniquement : un clic sur
     * la bulle (toggle play/pause) peut faire retomber brievement trackTitle
     * cote MPRIS (surtout les lecteurs navigateur, Brave/Firefox) avant que
     * le lecteur ne republie ses metadonnees completes — sans ce delai,
     * hasMedia clignotait faux/vrai en l'espace d'une frame et la bulle
     * disparaissait puis reapparaissait a chaque clic. N'amortit que la
     * DISPARITION (apparaitre reste instantane) : un vrai arret de lecture
     * met quand meme la bulle a jour en moins d'une seconde.
     */
    property bool hasMediaStable: hasMedia
    onHasMediaChanged: {
        if (hasMedia) {
            mediaHideDebounce.stop();
            pill.hasMediaStable = true;
        } else {
            mediaHideDebounce.restart();
        }
    }
    Timer {
        id: mediaHideDebounce
        interval: 700
        onTriggered: {
            pill.hasMediaStable = false;
            pill.mediaCardOpen = false;
        }
    }

    /**
     * Alerte batterie faible persistante (20/15/10/5%) : contrairement aux
     * notifications de battery_notify.sh (qui expirent seules), celle-ci
     * reste affichée jusqu'à un clic explicite sur OK, pour qu'un niveau bas
     * ne passe pas inaperçu pendant que l'écran est ailleurs.
     * batteryAlertPct est le seuil actif (0 = aucune alerte). ackFloor est le
     * seuil le plus bas déjà acquitté (100 = rien acquitté) : une fois OK
     * cliqué sur un seuil, ce même seuil (et tout seuil moins urgent, donc
     * plus haut) reste muet pour le reste de la décharge — mais un seuil plus
     * bas (plus urgent) peut encore s'afficher (escalade). Sans ce plancher,
     * un pourcentage qui oscille d'un point autour d'un seuil (bruit de
     * mesure UPower) redéclenchait la carte à chaque aller-retour : c'était
     * la source des nombreuses alertes répétées.
     */
    // Vide : la carte centrée de shell.qml (battAlertShown, 15/10/5/3%) est la
    // seule alerte persistante ; garder celle-ci faisait apparaître deux
    // cartes pour le même niveau.
    readonly property var batteryAlertLevels: []
    property int ackFloor: 100
    property int batteryAlertPct: 0
    readonly property string batteryAlertTitle: batteryAlertPct === 20
        ? "Pensez à brancher la batterie" : "Branchez le chargeur"
    Connections {
        target: Battery
        function onPctChanged() {
            if (!Battery.discharging) {
                pill.ackFloor = 100;
                pill.batteryAlertPct = 0;
                return;
            }
            for (var i = pill.batteryAlertLevels.length - 1; i >= 0; i--) {
                var lvl = pill.batteryAlertLevels[i];
                if (Battery.pct <= lvl && lvl < pill.ackFloor) {
                    pill.batteryAlertPct = lvl;
                    return;
                }
            }
            pill.batteryAlertPct = 0;
        }
    }

    readonly property var netDevices: (typeof Networking !== "undefined" && Networking && Networking.devices) ? Networking.devices.values : []
    readonly property var wifiDev: netDevices.find(function(d) { return d && d.type === DeviceType.Wifi }) || null
    readonly property bool wifiOn: (typeof Networking !== "undefined" && Networking) ? Networking.wifiEnabled : false
    readonly property var wifiNets: (wifiDev && wifiDev.networks) ? wifiDev.networks.values : []
    readonly property var wifiActive: wifiNets.find(function(n) { return n && n.connected }) || null
    readonly property real wifiLevel: (wifiActive && wifiActive.signalStrength) || 0
    readonly property string wifiIface: pill.wifiDev ? (pill.wifiDev.name || "wlan0") : "wlan0"
    readonly property var btAdapter: (typeof Bluetooth !== "undefined" && Bluetooth) ? Bluetooth.defaultAdapter : null
    readonly property bool btOn: btAdapter ? btAdapter.enabled === true : false
    readonly property var btDevices: (typeof Bluetooth !== "undefined" && Bluetooth && Bluetooth.devices) ? Bluetooth.devices.values : []
    readonly property var btConnected: btDevices.find(function(d) { return d && d.connected; }) || null
    /** Batterie de l'appareil Bluetooth connecté (%, -1 si l'appareil ne la donne pas), dans la tuile (24/12/2026). */
    readonly property int btBattery: {
        var d = btConnected;
        if (!d || d.battery === undefined || d.battery === null || d.battery <= 0) return -1;
        return Math.round(d.battery <= 1 ? d.battery * 100 : d.battery);
    }
    readonly property string btLabel: btConnected ? (btConnected.name || "Connecté") + (btBattery >= 0 ? " · " + btBattery + " %" : "") : ""

    readonly property var audioSink: Pipewire.defaultAudioSink
    readonly property bool audioMuted: audioSink && audioSink.audio ? audioSink.audio.muted : false
    readonly property real audioVolume: audioSink && audioSink.audio ? Math.max(0, Math.min(1, audioSink.audio.volume)) : 0
    readonly property var micSource: Pipewire.defaultAudioSource
    readonly property bool micMuted: micSource && micSource.audio ? micSource.audio.muted : false
    readonly property bool surfaceOpen: surface.length > 0
    property bool hoverLatch: false

    /**
     * False for the first seconds after the shell maps. Hyprland hands pointer
     * focus to a freshly mapped layer surface at the cursor's position, which
     * the window-level HoverHandler reads as a pill hover and latches the pill
     * open (issue #20). Latching only after boot settles filters that spurious
     * enter; a real hover during the window just expands late, harmlessly.
     */
    property bool bootSettled: false

    Timer {
        interval: 3000
        running: true
        onTriggered: pill.bootSettled = true
    }

    readonly property bool expanded: surfaceOpen || held || hoverLatch || (v2 && wifiCardOpen)

    /**
     * First expansion (hover, latch, held, or any surface) marks weather as
     * actually wanted, so its refresh/fetch network work starts only then. The
     * chip itself is always built and renders the cached forecast instantly.
     */
    onExpandedChanged: {
        if (pill.expanded)
            Weather.needed = true;
    }

    /**
     * The collapsed pill becomes a compact top-centre capsule when the "strip"
     * main display is picked: it docks flush against the top screen edge, so
     * its top corners square off while the bottom corners stay rounded — the
     * Dynamic Glacier silhouette. Window reservation and auto-hide behave
     * exactly like the other faces.
     */
    /** Affichage principal effectif : « dynamicv2 » (défaut ; les anciennes valeurs complet / barre / classic / system y retombent), « minimal » ou « stripmin ». */
    readonly property string face: Flags.dynamicV2 ? "dynamicv2" : Flags.mainDisplay
    /** Dynamic V2 : pilule (heure) → survol = petite carte (heure, date, lecture, espaces) → clic = centre de contrôle. Le centre de contrôle est alors l'île elle-même qui grandit (mode « dcc »). */
    readonly property bool v2: pill.face === "dynamicv2"
    /** Contenu du centre de contrôle de Complet : style et titres de Dynamic V2 (grille de 4 colonnes) ; faux = comme la carte Wi-Fi de Bubble (Flags.ccSimpleContent). */
    readonly property bool ccV2: v2 && !Flags.ccSimpleContent
    readonly property bool stripBar: pill.face === "stripmin"
    /** Bande minimale : l'heure seule (la Bande d'avant). */
    readonly property bool stripMin: pill.face === "stripmin"
    /** Transfert en cours : « · 3 min » ajouté discrètement à la date (Réglages › Apparence › « Progression dans l'île »). */
    readonly property string xferSuffix: (Flags.xferIsland && Activity.count > 0) ? "  ·  " + Activity.line : ""

    /** Île en bas de l'écran : les cartes qui s'ouvraient sous la pilule s'ouvrent au-dessus. */
    readonly property bool atBottom: Flags.islandEdge === "bottom"
    function belowY(gap, h) { return pill.atBottom ? -(h + gap) : pill.height + gap; }

    /**
     * True when this pill sits on the monitor Hyprland currently has focused.
     * Only used to drop the cursor latch on focus loss: `hidden` itself is
     * central and does not key off monitor focus, so transient (OSD/toast)
     * appearances retract on their own even on the focused monitor.
     */
    readonly property bool monFocused: {
        // Hyprland.focusedMonitor reste parfois nul : FocusMon prend le relais (hyprctl + évènements), sinon avec
        // plusieurs écrans aucune île n'était « active ».
        // Écran de l'île fixé dans Réglages : c'est lui, quel que soit le focus.
        if (Flags.islandScreen.length > 0 && Quickshell.screens.some(function (sc) { return sc.name === Flags.islandScreen; }))
            return pill.screenName === Flags.islandScreen;
        const m = FocusMon.name;
        return m ? m === pill.screenName : Quickshell.screens.length <= 1;
    }

    /**
     * Auto-hide mode retracts as soon as this monitor loses focus, even if the
     * cursor is still over the strip or pill: a click only expands the pill
     * temporarily, so focus loss (or cursor exit, via graceTimer) is what
     * releases the latch. Outside auto-hide the pill's pin still holds.
     */
    onMonFocusedChanged: if (!monFocused && Flags.autoHide) {
        revealSession = false;
        hoverLatch = false;
    }

    /**
     * True when a transient overlay owns the pill: an OSD flash (workspace,
     * volume, track, brightness, battery, record), a notification toast, or a
     * quick-record overlay. These pop the pill open without the cursor ever
     * getting involved, so the pill must let them finish and then retract on
     * its own — transients hold the pill up, but they leave no latch behind.
     */
    /** Téléchargement, copie ou archivage en cours (pas les torrents, qui durent des heures) : l'île reste ouverte pour montrer le nom, les minutes et la ligne de progression au lieu de se replier en encoche. */
    readonly property bool xferHold: Flags.xferIsland && !fullscreenMon && (Downloads.busy || Archiver.running || Copies.items.some(function (c) { return c.exit === null; }))
    // Téléchargement / copie / archivage en cours : l'île reste ouverte SAUF si le masquage automatique est activé (elle se replie quand même).
    readonly property bool transientLive: (xferHold && !Flags.autoHide) || toastActive || quickChoosing || quickCounting || batteryAlertPct > 0 || jellyChooserOpen || BackupUsb.confirmPending
        || recRenameOpen || clipCardHere || archMenuHere || authOpen || usbUnlockHere || keyringHere || powerHere || wipeHere || agendaShown || hiddenTagShown || (taskTagShown && !taskTagMasked) || specialView !== ""

    /**
     * True when the pill should retract off the top edge: auto-hide is on and
     * nothing is holding the pill open — no reveal session under the cursor, no
     * expansion (pin, latch or open surface), no in-flight file drop,
     * and no live transient overlay. This is the single central gate for
     * auto-hide: it deliberately does not key off monitor focus, so any
     * cursor-less appearance (a workspace switch, an OSD flash, a toast, a
     * quick-record overlay) retracts by itself once it is done. The reveal
     * strip above it still catches the pointer, so a hidden pill slides back in
     * on reach. Deliberately ignores raw `hovered`: the reveal session flag
     * (with its 350ms grace) is what keeps the pill up while the cursor is near
     * it, so a cursor sitting on the strip's edge cannot bounce it.
     */
    /** Décalage vertical du repli (écrit par shell.qml) : le débit Internet le compense pour rester affiché. */
    property real hideShift: 0
    /** Échelle du repli « Dynamic Island » (écrite par shell.qml) : les éléments qui doivent rester à taille normale la compensent. */
    property real hideScale: 1
    readonly property bool hidden: Flags.autoHide && !revealSession && !expanded && !dragActive
        && !transientLive
    /** Île repliée (masquage automatique) : les bulles de transfert se masquent aussi (Réglages › Apparence › Comportement). */
    readonly property bool xferMasked: Flags.xferHideWithIsland && hidden

    /** Id du special affiché sur ce moniteur, suivi par l'évènement
     *  activespecial (« special:nom,moniteur », nom vide à la fermeture) :
     *  lastIpcObject des moniteurs n'était pas rafraîchi à temps. */
    property string specialId: ""
    Connections {
        target: Hyprland
        function onRawEvent(event) {
            if (event.name !== "activespecial") return;
            var d = String(event.data || ""), k = d.lastIndexOf(",");
            if (d.slice(k + 1) !== pill.screenName) return;
            pill.specialId = d.slice(0, k).replace(/^special:/, "");
        }
    }
    /**
     * The special workspace shown on this pill's monitor, surfaced as a plain word
     * in place of the clock so it is obvious you are looking at the minimized stash
     * or the private space rather than your real desktop. Empty in the normal case.
     */
    readonly property string specialView: {
        var id = pill.specialId;
        if (!id) return "";
        if (id === "minimized") return "Minimise";
        if (id === "private") return "Prive";
        if (id === "stash") return "Reserve";
        return id.charAt(0).toUpperCase() + id.slice(1);
    }
    /** Rendez-vous dans 15 min (Agenda.qml) : il prend la place de l'heure,
     *  sauf quand un scratchpad est affiché. */
    readonly property bool agendaShown: pill.specialView === "" && Agenda.soon !== null
    /** Fenêtre masquée avec Mod (HiddenWindows) : témoin façon scratchpad, 3 s ;
     *  il passe devant le mot « Special » que Mod+Maj+I affiche en ouvrant l'espace. */
    readonly property bool hiddenTagShown: HiddenWindows.tagShown
    /** Action lancée depuis le menu Arch (GitHub, Saveconfig, clé USB, mises à jour) : état à la place de l'heure. */
    readonly property bool taskTagShown: ArchMenu.tagShown && !(ArchMenu.inBubble && !pill.stripBar && !pill.fullscreenMon) && pill.specialView === "" && !pill.hiddenTagShown
    /** Masquage automatique : la sauvegarde, la synchro GitHub, la mise à jour système ou homelab en cours (et leur « terminé ») ne retiennent plus l'île ; un échec la retient toujours. */
    /** Les lignes de progression de la tâche en cours disparaissent aussi quand l'île est repliée par le masquage. */
    readonly property bool taskTagLine: taskTagShown && !(taskTagMasked && hidden)
    readonly property bool taskTagMasked: Flags.xferHideWithIsland && Flags.autoHide && ArchMenu.tagState !== 3
    readonly property bool faceFree: pill.specialView === "" && !pill.agendaShown && !pill.hiddenTagShown && !pill.taskTagShown
    /** Une notification, ou la question de la sauvegarde USB (ConfirmToast) : la forme s'ouvre au centre comme pour une notification. */
    readonly property bool toastActive: Notifs.popups.length > 0 || BackupUsb.confirmPending
    readonly property bool osdActive: osd.flashing

    /**
     * A transient OSD (workspace switch, volume, brightness) that starts while
     * a non-critical toast is showing retires that toast permanently instead of
     * covering it and letting it reappear — a covered-and-returned toast reads
     * as a second notification. Critical toasts are never covered or retired:
     * the mode ladder gives them priority over the OSD.
     */
    onOsdActiveChanged: if (osdActive && toastActive && !Notifs.toastCritical && !BackupUsb.confirmPending) Notifs.clearPopups()

    /**
     * Quick-record overlays belong only to the focused monitor the keybind
     * targeted, so a single chooser and a single countdown toast appear. The
     * standalone chooser is suppressed while the morphing recorder surface owns the
     * pill; the countdown toast yields to the surface too (the surface shows its
     * own in-bar countdown there).
     */
    readonly property bool quickHere: ScreenRec.quickMon === screenName
    readonly property bool quickChoosing: quickHere && ScreenRec.quickChoosing && !surfaceOpen
    readonly property bool quickCounting: quickHere && ScreenRec.counting && !recorderOpen

    readonly property real restW: 160 * s
    /** Secondes de l'horloge : réglage de l'écran (Réglages › Bureau pour l'externe, Apparence pour le portable). */
    readonly property bool showSeconds: Flags.clockSecondsFor(screenName)
    /** Largeur minimale au repos : 160 px calés sur l'horloge avec secondes ; sans secondes l'île suit son contenu au lieu de rester large pour rien. */
    readonly property real restMinW: (showSeconds ? restW : 88 * s)
    readonly property real restH: 38 * s

    /**
     * Strip-face geometry: a compact top-centre notch pill. Its width is
     * computed explicitly (not from the row's implicit width); on a 1920px
     * screen the content lands around 500-600px wide.
     */
    readonly property real stripPad: 20 * s
    /** Écart entre la pilule et ses bulles (Bubble). */
    readonly property real bubGap: 24 * s
    readonly property real stripGap: 16 * s

    // Géométrie de la Bande (ukishima) : pochette + barres quand une musique joue, chrono d'enregistrement,
    // heure, espace actif, signal wifi, batterie. Pas de titre, de jour ni de clavier. La Bande minimale
    // (stripmin) ne garde que l'heure.
    readonly property real stripArtW: 22 * s
    readonly property real stripRecW: 9 * s + 6 * s + rest.stripRecTimeItem.implicitWidth
    /** Média dans la pilule (aussi en Barre fine) : lecteur MPRIS, ou lecture Jellyfin vue par le serveur. */
    readonly property bool stripMedia: Players.has || JellyNow.active
    /** Logo de l'appli qui joue, à la place de la pochette : jellyfin, youtube, mpv, telegram, spotify, vlc ("" = inconnu : pochette / icône). */
    readonly property string stripBrand: Players.has ? Players.brand : (JellyNow.active ? "jellyfin" : "")
    readonly property color stripBrandColor: Theme.cream   // logos de marque monochromes
    readonly property real stripFixedW: rest.stripTimeItem.implicitWidth + (stripMin ? 0
        : rest.stripWsItem.implicitWidth + rest.stripSigItem.implicitWidth + (Battery.present ? rest.stripBatItem.implicitWidth : 0))

    readonly property real stripFaceW: {
        let w = 2 * stripPad + stripFixedW + (stripMin ? 0 : (Battery.present ? 3 : 2) * stripGap);
        if (stripMedia) {
            w += stripArtW + stripGap;
        }
        if (ScreenRec.recording) w += stripRecW + stripGap;
        if (rest.stripTrayItem.visible) w += rest.stripTrayItem.implicitWidth + stripGap;
        if (MicUse.active || Camera.inUse) w += rest.stripDotsItem.implicitWidth + stripGap;
        if (rest.stripEtaItem.visible) w += rest.stripEtaItem.width + stripGap;
        if (YubiTouch.waiting) w += rest.stripKeyItem.implicitWidth + stripGap;
        return w;
    }
    /** Barre : le débit (avec le VPN) est soudé au bord droit de l'encoche, les deux ne font qu'une forme. */
    readonly property bool netAttached: stripBar && mode === "rest" && netWanted
    /** Bande : le début de Jellysync est collé à gauche de l'encoche. */
    readonly property real stripLeftW: 0
    readonly property real hoverPad: 20 * s
    /** Carte de survol V2 sans aucune lecture : elle se resserre sur le bloc heure + semaine (marges de 22 px), qui se retrouve centré. */
    readonly property bool hoverNoMedia: v2 && !Players.has && !JellyNow.active
    readonly property real hoverW: v2 ? (hoverNoMedia ? hoverRightW + 44 * s : 660 * s) : hover.hoverRowItem.implicitWidth + 2 * hoverPad
    /** Cours / événements restants aujourd'hui : une bande s'ajoute en bas de la carte de survol tant qu'il y en a. */
    readonly property var hoverEvents: Events.upcoming(clock.now)
    readonly property real hoverEventH: v2 && hoverEvents.length > 0 ? 38 * s : 0
    /** Micro / webcam utilisés : une ligne chacun en bas de la carte de survol. */
    readonly property int privacyLines: (MicUse.active ? 1 : 0) + (Camera.inUse ? 1 : 0)
    readonly property real hoverPrivacyH: privacyLines > 0 ? (privacyLines * 18 + 4) * s : 0
    readonly property real hoverH: v2 ? 142 * s + hoverEventH + hoverPrivacyH : 58 * s + hoverPrivacyH
    /** Bloc de droite de la carte de survol V2 (semaine) : l'heure est centrée dessus. */
    readonly property real hoverRightW: 210 * s
    readonly property real launcherW: 360 * s
    // Plus large quand un aperçu agrandi est affiché (survol d'une ligne).
    readonly property real clipboardW: (Cliphist.previewEntry ? 660 : 360) * s
    readonly property real clipboardH: (Cliphist.previewEntry ? 350 : 332) * s
    readonly property real wallpaperW: 720 * s
    readonly property real wallpaperH: 172 * s
    readonly property real powerW: 430 * s
    readonly property real powerH: 118 * s
    readonly property real batteryW: 316 * s
    readonly property real wifiW: 272 * s
    readonly property real btW: 286 * s
    readonly property real recorderW: 384 * s
    readonly property real sysmonW: 392 * s
    readonly property real mediaW: 470 * s
    readonly property real mediaH: 132 * s
    readonly property real settingsScale: 0.9
    readonly property real settingsW: 392 * s * settingsScale
    readonly property real toastW: 342 * s
    /** Mot de passe polkit : l'île se transforme en carte (comme une notification). */
    readonly property real authW: 324 * s
    /** Presse-papier intelligent (lien, couleur, IP copiés) : l'île elle-même devient la carte (mode « clip »). */
    readonly property real clipW: 324 * s
    readonly property real quickChooseW: 408 * s
    readonly property real quickChooseH: (ScreenRec.quickKind === "photo" ? 148 : 188) * s
    readonly property real quickCountW: 150 * s
    readonly property real quickCountH: 64 * s
    readonly property real dragOverW: 300 * s
    readonly property real dragOverH: 126 * s
    readonly property real restCorner: 18 * s
    readonly property real openCorner: 22 * s

    /**
     * Latch-once lazy load. Every surface sleeps in an inactive Loader until its
     * first open; the size and ame thunks below resolve items through here by
     * surface name. The ordering is the trick: flip `active` before any read of
     * the loader, so the calling binding never has the loader registered as a
     * dep when the flip fires mid-evaluation (that read-then-write would be a
     * binding loop). The write is idempotent and the Loader loads synchronously,
     * so a first open reads the real implicitHeight in the same evaluation and
     * the morph target is exact. When a surface leaves, scheduleUnload starts
     * its own tail; opening it again before the tail fires cancels the drop, so
     * only surfaces that stay closed actually unload.
     */
    function surfaceItem(name) {
        if (!pill.loaders[name])
            return null;
        const ld = pill.loaders[name]();
        if (!ld)
            return null;
        ld.active = true;
        pill.cancelUnload(name);
        return ld.item;
    }

    /**
     * Single source of truth for every morphing surface, keyed by its `surface`
     * string. Each entry owns the surface's target size (a thunk so the geometry
     * it reads registers as a live dep of targetSize) and a thunk resolving the
     * surface item Ame anchors to while it is open (null = Ame falls back to the
     * pill's own hover or wake anchor). `mode`, `targetSize` and `ameSurface` all
     * derive from this, so adding a surface is one entry here plus its Loader —
     * no parallel ternary chains to keep in lockstep.
     */
    readonly property var surfaces: ({
        overview:  { size: () => { const it = surfaceItem("overview"); return Qt.size(it.implicitWidth + 36 * s, it.implicitHeight + 32 * s); }, ame: () => surfaceItem("overview") },
        calendar:  { size: () => { const it = surfaceItem("calendar"); return Qt.size((it.implicitWidth > 0 ? it.implicitWidth : 282 * s) + 36 * s, it.implicitHeight + 32 * s); }, ame: () => surfaceItem("calendar") },
        weather:   { size: () => { const it = surfaceItem("weather"); return Qt.size((it.implicitWidth > 0 ? it.implicitWidth : 282 * s) + 36 * s, it.implicitHeight + 32 * s); }, ame: () => surfaceItem("weather") },
        notif:     { size: () => { const it = surfaceItem("notif"); return Qt.size((it.implicitWidth > 0 ? it.implicitWidth : 320 * s) + 36 * s, it.implicitHeight + 32 * s); }, ame: () => surfaceItem("notif") },
        launcher:  { size: () => Qt.size(launcherW, surfaceItem("launcher").implicitHeight + 29 * s), ame: () => surfaceItem("launcher") },
        jellyhist: { size: () => { surfaceItem("jellyhist"); return Qt.size(480 * s, Math.max(180, Math.min(520, 120 + (jellyHistTab === "queue" ? (Jellysync.queueCount + 1) * 48 : Jellysync.history.length * 34))) * s); }, ame: () => surfaceItem("jellyhist") },
        clipboard: { size: () => { const it = surfaceItem("clipboard"); return Qt.size(it && it.historyEmpty ? 360 * s : clipboardW, it && it.historyEmpty ? it.emptyH + 29 * s : clipboardH); }, ame: () => surfaceItem("clipboard") },
        wallpaper: { size: () => { surfaceItem("wallpaper"); return Qt.size(wallpaperW, wallpaperH); }, ame: () => null },
        power:     { size: () => { surfaceItem("power"); return Qt.size(powerW, powerH); }, ame: () => surfaceItem("power") },
        disposition: { size: () => { const it = surfaceItem("disposition"); return Qt.size(it.implicitWidth + 34 * s, it.implicitHeight + 28 * s); }, ame: () => surfaceItem("disposition") },
        wifi:      { size: () => Qt.size(wifiW, surfaceItem("wifi").implicitHeight + 26 * s), ame: () => surfaceItem("wifi") },
        bt:        { size: () => Qt.size(btW, surfaceItem("bt").implicitHeight + 26 * s), ame: () => surfaceItem("bt") },
        battery:   { size: () => Qt.size(batteryW, surfaceItem("battery").implicitHeight + 26 * s), ame: () => surfaceItem("battery") },
        recorder:  { size: () => Qt.size(recorderW, surfaceItem("recorder").implicitHeight + 33 * s), ame: () => surfaceItem("recorder") },
        sysmon:    { size: () => Qt.size(sysmonW, surfaceItem("sysmon").implicitHeight + 33 * s), ame: () => surfaceItem("sysmon") },
        media:     { size: () => { const it = surfaceItem("media"); return Qt.size(it && it.desiredW > 0 ? it.desiredW : mediaW, it && it.desiredH > 0 ? it.desiredH : mediaH); }, ame: () => surfaceItem("media") },
        update:     { size: () => Qt.size(settingsW, surfaceItem("update").implicitHeight + 29 * s), ame: () => surfaceItem("update") },
        apercu    : { size: () => Qt.size(settingsW, surfaceItem("apercu").implicitHeight + 29 * s), ame: () => surfaceItem("apercu") },
        alertes: { size: () => Qt.size(settingsW, surfaceItem("alertes").implicitHeight + 29 * s), ame: () => surfaceItem("alertes") },
        raccourcis: { size: () => Qt.size(settingsW, surfaceItem("raccourcis").implicitHeight + 29 * s), ame: () => surfaceItem("raccourcis") },
        synchro: { size: () => Qt.size(settingsW, surfaceItem("synchro").implicitHeight + 29 * s), ame: () => surfaceItem("synchro") },
        disques: { size: () => Qt.size(settingsW, surfaceItem("disques").implicitHeight + 29 * s), ame: () => surfaceItem("disques") },
    })

    /**
     * Loader lookup by surface name, as thunks so the map never pins a loader
     * before it is built. The unload machinery keeps every closed surface
     * resident for its own tiered countdown, then drops it — so opening a
     * surface pays its build cost once, and re-opening within the tail is
     * instant.
     */
    readonly property var loaders: ({
        calendar:   () => ldCalendar,
        overview:   () => ldOverview,
        weather:    () => ldWeather,
        notif:      () => ldNotif,
        launcher:   () => ldLauncher,
        clipboard:  () => ldClip,
        jellyhist:  () => ldJellyHist,
        wallpaper:  () => ldWall,
        power:      () => ldPower,
        disposition: () => ldDisposition,
        wifi:       () => ldWifi,
        bt:         () => ldBt,
        battery:    () => ldBattery,
        recorder:   () => ldRecorder,
        sysmon:     () => ldSysmon,
        media:      () => ldMedia,
        update:     () => ldUpdate,
        apercu    : () => ldApercu,
        alertes:     () => ldAlertes,
        raccourcis:  () => ldRaccourcis,
        synchro:     () => ldSynchro,
        disques:     () => ldDisques,
    })

    /**
     * Arm a closed surface's own tail. Only surfaces that are actually loaded
     * are tracked, so a name can never sit in the map pointing at an inactive
     * loader. Reopening the surface before the tail elapses has already called
     * cancelUnload by the time this could re-fire, so the countdown restarts
     * on the next close — "open again before its tier elapses, stay alive".
     */
    function scheduleUnload(name) {
        if (!name || !pill.loaders[name])
            return;
        const ld = pill.loaders[name]();
        if (!ld || !ld.active)
            return;
        pill.closedAt[name] = Date.now();
        sweepTimer.start();
    }

    function cancelUnload(name) {
        if (!name)
            return;
        delete pill.closedAt[name];
        if (Object.keys(pill.closedAt).length === 0)
            sweepTimer.stop();
    }

    /**
     * This surface's own idle window, from the tier map by surface name.
     * Loaders not actually defined (typo'd or removed names) fall through to
     * the full default so they never evict accidentally early.
     */
    function idleFor(name) {
        var v = pill.unloadIdleMs[name];
        if (v === undefined)
            v = pill.unloadIdleMs.default;
        return v;
    }

    /**
     * Periodic sweep. Each closed surface carries its own timestamp, so every
     * one is dropped independently once its own tier has elapsed; unloading one
     * never shortens or lengthens another's countdown.
     */
    Timer {
        id: sweepTimer
        interval: 5000
        repeat: true
        running: false
        onTriggered: {
            var now = Date.now();
            var names = Object.keys(pill.closedAt);
            var keeps = false;
            var dropped = false;
            for (var i = 0; i < names.length; i++) {
                var name = names[i];
                if (now - pill.closedAt[name] >= pill.idleFor(name)) {
                    const fn = pill.loaders[name];
                    const ld = fn ? fn() : null;
                    if (ld && ld.active) {
                        ld.active = false;
                        dropped = true;
                    }
                    delete pill.closedAt[name];
                } else {
                    keeps = true;
                }
            }
            if (dropped)
                Qt.callLater(pill.reapJs);
            if (!keeps)
                sweepTimer.stop();
        }
    }

    /**
     * Detached JS models/closures outlive a Loader teardown until the engine's
     * next major collection. A GC right after an eviction reclaims those
     * wrappers up-front instead of piling into a later spike. Guarded because
     * the `gc` global is not available in every JS environment.
     */
    function reapJs() {
        if (typeof gc === "function")
            gc();
    }

    /**
     * Drop every closed surface now, regardless of how much of its tail is
     * left. The open surface is never in `closedAt`, so it is untouched. This
     * is what the unloadAll IPC routes to every pill.
     */
    function unloadClosedSurfaces() {
        var names = Object.keys(pill.closedAt);
        var dropped = false;
        for (var i = 0; i < names.length; i++) {
            const fn = pill.loaders[names[i]];
            const ld = fn ? fn() : null;
            if (ld && ld.active) {
                ld.active = false;
                dropped = true;
            }
            delete pill.closedAt[names[i]];
        }
        sweepTimer.stop();
        if (dropped)
            Qt.callLater(pill.reapJs);
    }

    readonly property string mode: dragActive ? "dragOver"
        : (authOpen ? "auth"
        : (powerHere ? "powercount"
        : (wipeHere ? "wipeconfirm"
        : (keyringHere ? "keyring"
        : (batteryAlertPct > 0 ? "battalert"
        : (surfaceOpen && surfaces[surface] !== undefined ? surface
        : (quickChoosing ? "quickChoose"
        : (quickCounting ? "quickCount"
        : (v2 && wifiCardOpen && !stripBar ? "dcc"
        : (clipCardHere ? "clip"
        : (usbUnlockHere ? "usbunlock"
        : (archMenuHere ? "archmenu"
        : (jellyChooserOpen ? "jellychoose"
        : (recRenameOpen ? "recrename"
        : (toastActive && Notifs.toastCritical && !held ? "toast"
        : (toastActive && !held ? "toast"
        : (expanded ? "hover" : "rest")))))))))))))))))

    /**
     * AppImage drag-install state, live only while a file hovers the resting pill.
     * `dragStage` walks hover -> installing -> done, or bad for a non-AppImage drop.
     */
    property bool dragActive: false
    property string dragName: ""
    property string dragStage: ""

    signal requestSurface(string name)
    signal requestClose()
    /** Carte de test de débit (NetTestCard.qml, shell.qml) : flotte au
     *  centre de l'écran, hors du système de surfaces morphant ancrées au
     *  pill ci-dessus — signal dédié plutôt que requestSurface/subNavigate. */
    signal requestNetTestCard()

    /**
     * Forward an arrow-key nudge to the open mixer's targeted fader. Returns true
     * when the mixer is open and a fader consumed the step.
     */
    function mixerStep(deltaPct) {
        return false;  // mixer supprimé
    }

    /**
     * Move the open mixer's keyboard focus across the fader row; `dir` is +1
     * (right) or -1 (left). No-op unless the mixer is open.
     */
    function mixerFocusMove(dir) {
        // mixer supprimé : rien à déplacer
    }

    /**
     * Forward an arrow-key nudge to the open recorder's focused audio fader.
     * Returns true when the recorder is open and a revealed fader consumed it.
     */
    function recorderStep(deltaPct) {
        return (pill.recorderOpen && ldRecorder.item) ? ldRecorder.item.stepFocused(deltaPct) : false;
    }

    /**
     * Resolve which settings-family surface owns keyboard row navigation right
     * now: the category index or one of its morphing sub-surfaces. Returns null
     * when none of them is open.
     */
    function rowNavSurface() {
        if (pill.subSettingsLike)
            return wifiCard.subLoaderRef.item;
        return null;
    }

    /**
     * Move the focused settings row by `dir` (+1 down, -1 up), carrying the soul
     * seam. Returns true when a settings-family surface is open and consumed it.
     */
    function settingsMove(dir) {
        var nav = pill.rowNavSurface();
        if (!nav)
            return false;
        nav.kbMove(dir);
        return true;
    }

    /**
     * Step the focused settings row's control: a segmented choice cycles by
     * `dir`, a toggle is set on (dir > 0) or off. Returns true when consumed.
     */
    function settingsAdjust(dir) {
        var nav = pill.rowNavSurface();
        if (!nav)
            return false;
        nav.kbAdjust(dir);
        return true;
    }

    /**
     * Activate the focused settings row: a toggle flips, a nav row opens its
     * sub-surface. Returns true when a settings-family surface is open.
     */
    function settingsActivate() {
        var nav = pill.rowNavSurface();
        if (!nav)
            return false;
        nav.kbActivate();
        return true;
    }

    /** Tuile choisie dans l'enregistrement rapide : « window » ou le nom d'un écran. La carte se ferme, puis la cible se prépare. */
    function quickChooseSource(kind) {
        ScreenRec.quickChoosing = false;
        if (ScreenRec.quickKind === "photo") {
            if (kind === "window")
                Shot.capture("region", 0);
            else
                Shot.screen(kind);
        } else if (kind === "window")
            ScreenRec.pickRegion();
        else if (kind === "last")
            ScreenRec.prepareLast();
        else
            ScreenRec.prepareScreen(kind);
    }

    /**
     * Step the open surface back one level when its header bar is clicked: a
     * settings sub-surface (display, theme, interface, font picker) returns to
     * the appearance index, and the index or any other surface dismisses to the
     * hover pill. Empty space in the body never triggers this.
     */
    function surfaceBack() {
        pill.requestClose();
    }

    /**
     * Slide the open wallpaper strip's focus by `dir` thumbs; +1 is right (older)
     * and -1 is left (newer). No-op unless the wallpaper surface is open.
     */
    function wallpaperMove(dir) {
        if (pill.wallpaperOpen && ldWall.item)
            ldWall.item.move(dir);
    }

    /**
     * Apply the wallpaper strip's focused thumb through wallpaper.sh. The
     * surface stays open so the pick can be iterated. No-op unless the
     * wallpaper surface is open.
     */
    function wallpaperActivate() {
        if (pill.wallpaperOpen && ldWall.item)
            ldWall.item.activate();
    }

    readonly property bool wallpaperSearching: pill.wallpaperOpen && ldWall.item !== null && ldWall.item.searching

    /**
     * Route the first printable keystroke over the open wallpaper strip into
     * the name filter seeded with that character. No-op unless the wallpaper
     * surface is open.
     */
    function wallpaperType(ch) {
        if (pill.wallpaperOpen && ldWall.item)
            ldWall.item.startSearch(ch);
    }

    readonly property bool wallpaperMenuOpen: pill.wallpaperOpen && ldWall.item !== null && ldWall.item.menuOpen

    /**
     * Move the open wallpaper dropdown's cursor by `dir` rows. No-op unless a
     * dropdown (filter or fit) is open.
     */
    function wallpaperMenuMove(dir) {
        if (pill.wallpaperMenuOpen)
            ldWall.item.menuMove(dir);
    }

    /**
     * Pick the open wallpaper dropdown's currently keyed row. No-op unless a
     * dropdown is open.
     */
    function wallpaperMenuPick() {
        if (pill.wallpaperMenuOpen)
            ldWall.item.menuPick();
    }

    /**
     * Close any open wallpaper dropdown without picking, so Escape backs out
     * of just the menu rather than the whole strip.
     */
    function wallpaperMenuClose() {
        if (pill.wallpaperMenuOpen)
            ldWall.item.menuClose();
    }

    /**
     * Slide the open power surface's keyboard focus by `dir` tiles; +1 is right
     * and -1 is left. No-op unless the power surface is open.
     */
    function powerMove(dir) {
        if (pill.powerOpen && ldPower.item)
            ldPower.item.move(dir);
    }

    /**
     * Enter pressed on the open power surface's focused tile: fires a safe tile
     * at once, latches a destructive tile's heat hold. Returns true when a tile
     * consumed the key. No-op (false) unless the power surface is open.
     */
    function powerPress() {
        return (pill.powerOpen && ldPower.item) ? ldPower.item.pressFocused() : false;
    }

    /**
     * Enter released on the open power surface: drains an unfinished destructive
     * hold so a key let go before the fill completes never confirms.
     */
    function powerRelease() {
        if (pill.powerOpen && ldPower.item)
            ldPower.item.releaseFocused();
    }

    onSurfaceOpenChanged: if (surfaceOpen) {
        pinned = false;
        revealSession = false;
        hoverLatch = false;
        revealTimer.stop();
        if (quickHere && ScreenRec.quickChoosing) {
            ScreenRec.quickChoosing = false;
        }
        /** Une surface qui s'ouvre au centre (ex: Réglages depuis l'engrenage
         *  de la carte wifi) reprend la place : la carte se replie tout de
         *  suite au lieu de rester accrochée sous le pill agrandi, décalée
         *  vers le bas avec lui. */
        wifiCardCloseTimer.stop();
        setWifiCardView("");
        wifiCardOpen = false;
    }

    QtObject {
        id: clock
        readonly property var loc: Qt.locale("fr_FR")
        readonly property var now: sysClock.date
        readonly property string timeFormat: (Flags.time12h ? "h:mm" : "HH:mm")
            + (pill.showSeconds ? ":ss" : "")
            + (Flags.time12h ? " AP" : "")
        readonly property string hhmm: Qt.formatTime(now, timeFormat)
        readonly property string date: loc.toString(now, "ddd d MMM")
        readonly property string weekday: loc.toString(now, "ddd")
        /** Date complète (Dynamic V2) : « Jeudi 12 novembre ». */
        readonly property string dateLong: { var d = loc.toString(now, "dddd d MMMM"); return d.charAt(0).toUpperCase() + d.slice(1); }
    }

    SystemClock {
        id: sysClock
        precision: pill.showSeconds ? SystemClock.Seconds : SystemClock.Minutes
    }

    /**
     * Re-sync the clock when the machine wakes from sleep or lid close.
     * SystemClock's internal timer is monotonic, so it does not advance while
     * suspended and the displayed time stays frozen at the pre-sleep minute
     * until that timer drains. systemd-logind broadcasts PrepareForSleep(true)
     * before suspending and PrepareForSleep(false) on wake; on the wake signal
     * we re-enable the clock to force it to re-read the wall clock immediately.
     * Le signal vient de Singletons/Veille.qml (un seul dbus-monitor pour tous les écrans).
     */
    Connections {
        target: Veille
        function onResumed() {
            sysClock.enabled = false;
            sysClock.enabled = true;
        }
    }

    /** Coins d'une notification : grands (carte très arrondie comme chez Apple) ; dans la Bande collée au bord, coins du bas seulement. */
    readonly property real toastCorner: pill.stripBar ? openCorner : 30 * s
    property real morphRadius: (mode === "rest" || mode === "hover") ? restCorner : (mode === "toast" ? toastCorner : openCorner)

    /**
     * Target geometry for the non-surface morph modes. Surface sizes come from
     * the `surfaces` descriptor; these are the pill's own modes that have no
     * surface item. Thunks so the properties they read register as live deps of
     * targetSize. osd uses its own content-driven size — the workspace flash
     * fits its dot row (so it stays short even on the wide strip notch) while
     * volume/brightness/record keep their fixed widths. The toast keeps its
     * fixed width and sizes its height to the notification.
     */
    readonly property var modeSize: ({
        toast: () => {
            var it = BackupUsb.confirmPending ? confirmLoader.item : toastLoader.item;
            // Largeur : standard, sauf notification d'une ligne qui se resserre sur son texte (jamais plus large que l'écran).
            var w = Math.min(toastW, Math.max(120 * s, screenW - 32 * s));
            if (it && !BackupUsb.confirmPending && it.preferredW > 0) w = Math.min(w, Math.max(150 * s, it.preferredW + 40 * s));
            return Qt.size(w, it ? it.implicitHeight + 24 * s : restH);
        },
        auth: () => Qt.size(authW, authCard.height),
        clip: () => Qt.size(clipW, clipCard.height),
        usbunlock: () => Qt.size(clipW, usbUnlockCard.height),
        archmenu: () => Qt.size(archMenuCard.width + 24 * s, archMenuCard.height),
        keyring: () => Qt.size(keyringCard.width + 24 * s, keyringCard.height),
        powercount: () => Qt.size(powerCard.width + 24 * s, powerCard.height + 8 * s),
        wipeconfirm: () => Qt.size(wipeCard.width + 24 * s, wipeCard.height + 8 * s),
        battalert: () => Qt.size(batteryAlert.width + 24 * s, batteryAlert.height),
        jellychoose: () => Qt.size(jellyChooser.width + 24 * s, jellyChooser.height),
        recrename: () => Qt.size(recRenameCard.width + 24 * s, recRenameCard.height),
        hover: () => Qt.size(hoverW, hoverH),
        dcc: () => Qt.size(wifiCard.width, wifiCard.height),
        quickChoose: () => Qt.size(quickChooseW, quickChooseH),
        quickCount:  () => Qt.size(quickCountW, quickCountH),
        dragOver:    () => Qt.size(dragOverW, dragOverH),
    })

    /**
     * The pill's resting size for the current display mode.
     */
    readonly property size restSize: stripBar
        ? Qt.size(Math.max(restW, stripFaceW, agendaShown ? rest.agendaTagItem.implicitWidth + 40 * s : 0, tagW), restH)
        : Qt.size(Math.max(restMinW, rest.restRowItem.implicitWidth + 36 * s, agendaShown ? rest.agendaTagItem.implicitWidth + 40 * s : 0, tagW), restH)
    /** Largeur du témoin affiché à la place de l'heure (scratchpad ouvert ou fenêtre masquée) : sans elle, un nom long
     *  (« Qbittorrent ») dépassait de l'île dès que l'heure, plus étroite sans secondes, ne suffisait plus à le contenir. */
    readonly property real tagW: rest.specialTagItem.visible ? rest.specialTagItem.implicitWidth + 40 * s
        : (rest.hiddenTagItem.visible ? rest.hiddenTagItem.implicitWidth + 40 * s : (rest.taskTagItem.visible ? rest.taskTagItem.implicitWidth + 40 * s : 0))

    readonly property size targetSize: {
        const sf = surfaces[mode];
        if (sf)
            return sf.size();
        const f = modeSize[mode];
        if (f)
            return f();
        return restSize;
    }
    readonly property real targetW: targetSize.width
    readonly property real targetH: targetSize.height

    /** Geste à trois doigts (shell.qml) : part du chemin parcourue vers la surface tant que les doigts la tiennent, -1 sinon. */
    property real dragP: -1
    property bool dragging: false
    onDraggingChanged: if (dragging) { const it = surfaceItem(surface); if (it) it.settled = false; }

    width: dragP < 0 ? targetW : restSize.width + (targetW - restSize.width) * dragP
    height: dragP < 0 ? targetH : restSize.height + (targetH - restSize.height) * dragP

    /**
     * How settled the pill is into its target geometry: 0 while the morph is far
     * away, 1 once it arrives. Content opacities key off this, not their own
     * timers, so a surface fades in as the pill reaches full size, never over a
     * half-grown pill.
     */
    readonly property real morphCloseness: {
        // Pendant le geste, le contenu s'éclaircit avec les doigts (sans jamais se figer « posé »).
        if (dragP >= 0) return Math.max(0, Math.min(0.9, dragP));
        // Zone morte en verre liquide : le petit dépassement du rebond ne doit pas refaire pâlir le contenu.
        const d = Math.max(Math.abs(width - targetW), Math.abs(height - targetH)) - (Motion.island ? 22 * s : 0);
        return 1 - Math.min(1, Math.max(0, d) / (110 * s));
    }

    /**
     * Gate the soul bead until the hover morph has arrived and its icons exist.
     * Fire it earlier and the bead aims at anchors that aren't laid out yet.
     * Latched so small width changes inside hover (workspace dot growing, tray
     * icons appearing) don't flicker the bead off.
     */
    property bool hoverSoulGate: false
    readonly property bool hoverArrived: mode === "hover" && morphCloseness > 0.55
    onHoverArrivedChanged: if (hoverArrived) hoverSoulGate = true

    /**
     * Rest and hover sit a few dozen pixels apart, so the 420ms morph is nearly
     * all settle tail on that hop and reads sluggish. Both endpoints in the
     * rest/hover pair get the shorter glide; every real surface morph keeps the
     * full duration.
     */
    property string lastMode: "rest"
    property bool hoverHop: false

    /** Le contenu d'une notification n'apparaît qu'une fois la forme à moitié ouverte (sinon il s'entasse dans une boîte minuscule) : fondu, léger zoom et flou qui se dissipe. */
    property bool toastReveal: false
    Timer { id: toastRevealTimer; interval: Motion.ms(150); onTriggered: pill.toastReveal = true }
    onModeChanged: {
        if (mode === "toast") toastRevealTimer.restart();
        else { toastRevealTimer.stop(); toastReveal = false; }
        hoverHop = (mode === "hover" || mode === "rest") && (lastMode === "hover" || lastMode === "rest");
        lastMode = mode;
        if (mode !== "hover") {
            hoverSoulGate = false;
            soulTarget = "";
            soulWsIndex = -1;
        }
    }
    property string soulTarget: ""
    property int soulWsIndex: -1

    Behavior on width { NumberAnimation { id: morphAnimW; duration: pill.dragging ? Motion.ms(110) : pill.hoverHop ? Motion.glide : (pill.mode === "toast" ? Motion.toastMorph : Motion.morph); easing.type: pill.dragging ? Easing.OutQuad : Motion.easeMorph; easing.bezierCurve: pill.mode === "toast" ? Motion.toastCurve : Motion.morphCurve } }
    /** Duration à 0 pendant Notifs.clearing : quand le centre de
     *  notifications (Link) est ouvert et qu'on fait "Tout effacer",
     *  Notifs.groups rétrécit une fois par notification fermée (chacune fait
     *  un aller-retour avec le démon) — sans ce garde-fou, tout le corps de
     *  l'île rejouait ce morph à chaque suppression et tremblait au lieu de
     *  se réajuster une seule fois. */
    Behavior on height { NumberAnimation { id: morphAnimH; duration: pill.dragging ? Motion.ms(110) : Notifs.clearing ? 0 : (pill.hoverHop ? Motion.glide : (pill.mode === "toast" ? Motion.toastMorph : Motion.morph)); easing.type: pill.dragging ? Easing.OutQuad : Motion.easeMorph; easing.bezierCurve: pill.mode === "toast" ? Motion.toastCurve : Motion.morphCurve } }
    Behavior on morphRadius { NumberAnimation { id: morphAnimR; duration: pill.hoverHop ? Motion.glide : (pill.mode === "toast" ? Motion.toastMorph : Motion.morph); easing.type: Motion.easeMorph; easing.bezierCurve: pill.mode === "toast" ? Motion.toastCurve : Motion.morphCurve } }

    /**
     * True while any morph axis animates. The body's effect layer (live drop
     * shadow) re-renders its offscreen buffer at every size step, on every
     * monitor, so it is the top per-frame cost of a morph; dropping the shadow
     * mid-flight and restoring it on settle keeps the morph cheap (issue #20).
     */
    readonly property bool morphing: dragging || morphAnimW.running || morphAnimH.running || morphAnimR.running

    DropNeck { host: pill; bubble: wifiBubble }
    DropNeck { host: pill; bubble: mediaBubble; leftSide: true }

    WifiBubble { id: wifiBubble; host: pill }

    BatteryRing { id: batteryRing; host: pill; bubble: wifiBubble }

    MediaRing { id: mediaRing; host: pill; bubble: mediaBubble }

    MediaBubble { id: mediaBubble; host: pill; peekTimer: mediaPeekTimer }

    /**
     * Couleur dominante de la pochette : remplace l'accent fixe dans la
     * pastille (anneau, égaliseur), la carte (bordure, onde, bouton lecture)
     * et la mini-capsule. Calculée sur une vignette 24×24 (Canvas : marche
     * aussi pour les pochettes en ligne), en privilégiant les pixels vifs ;
     * éclaircie si trop sombre. Sans pochette : l'accent de l'île.
     */
    property color mediaAccent: Theme.vermLit
    Behavior on mediaAccent { ColorAnimation { duration: Motion.morph } }
    /** Couleur utilisée par la pastille, l'anneau, la carte et la mini-capsule : en Material, la couleur générée (matugen / pywal) comme toutes les tuiles ; sinon la couleur dominante de la pochette. */
    readonly property color mediaTint: Ui.material ? Theme.vermLit : mediaAccent
    Image {
        id: accentSrc
        source: Players.artUrl
        asynchronous: true
        sourceSize: Qt.size(24, 24)
        visible: false
        onStatusChanged: {
            if (status === Image.Ready) accentCanvas.requestPaint();
            else if (status === Image.Error || status === Image.Null) pill.mediaAccent = Theme.vermLit;
        }
    }
    Connections {
        target: Players
        function onArtUrlChanged() { if (!Players.artUrl) pill.mediaAccent = Theme.vermLit; }
    }
    Canvas {
        id: accentCanvas
        width: 24
        height: 24
        opacity: 0.002
        enabled: false
        onPaint: {
            var ctx = getContext("2d");
            ctx.reset();
            if (accentSrc.status !== Image.Ready) return;
            ctx.drawImage(accentSrc, 0, 0, 24, 24);
            var d = ctx.getImageData(0, 0, 24, 24).data, r = 0, g = 0, b = 0, w = 0;
            for (var i = 0; i < d.length; i += 4) {
                var R = d[i], G = d[i + 1], B = d[i + 2];
                var mx = Math.max(R, G, B), mn = Math.min(R, G, B);
                if (mx < 40) continue;
                var sat = (mx - mn) / mx, k = sat * sat * (mx / 255) + 0.002;
                r += R * k; g += G * k; b += B * k; w += k;
            }
            if (w <= 0) { pill.mediaAccent = Theme.vermLit; return; }
            var c = Qt.rgba(r / w / 255, g / w / 255, b / w / 255, 1);
            if (c.hslHue < 0 || c.hslSaturation < 0.12) { pill.mediaAccent = Theme.vermLit; return; }
            pill.mediaAccent = Qt.hsla(c.hslHue, Math.max(0.45, c.hslSaturation),
                Math.min(0.68, Math.max(0.52, c.hslLightness)), 1);
            ctx.reset();
        }
    }

    Timer {
        id: mediaPeekTimer
        interval: mediaBubble.hoverOn ? 700 : 380
        // Survol de la bulle (ou de la carte) : la carte média s'ouvre en zoom ;
        // elle se referme quand le pointeur part, sauf si un clic l'a épinglée.
        onTriggered: {
            const over = mediaBubble.hoverOn || mediaCard.hoverOn;
            if (over && !pill.mediaCardOpen && mediaBubble.shown)
                pill.mediaCardOpen = true;
            else if (!over && pill.mediaCardOpen && !pill.mediaCardPinned)
                pill.mediaCardOpen = false;
        }
    }
    /** Carte épinglée par un clic : reste ouverte sans survol. */
    property bool mediaCardPinned: false
    onMediaCardOpenChanged: {
        if (!mediaCardOpen) mediaCardPinned = false;
    }

    /**
     * Cliquer sur [[mediaBubble]] affiche / masque cette carte détachée à
     * gauche, miroir de wifiCard : ancrée par son bord DROIT sur la bulle
     * (donc s'étend vers la GAUCHE, symétrique du côté wifi).
     */
    /** Ouverte / fermée au clic sur la bulle (plus au survol). */
    property bool mediaCardOpen: false

    /**
     * Fenêtre Hyprland du lecteur actif : classe de fenêtre = desktopEntry ou
     * identité MPRIS (mpv, firefox, brave-origin, spotify…). Si plusieurs
     * fenêtres collent, celle dont le titre contient le morceau gagne. Rien
     * si on est déjà dessus. Passe par hyprctl : Hyprland.dispatch() est
     * cassé avec la config Lua.
     */
    function focusPlayerWindow() {
        var p = Players.active;
        if (!p)
            return;
        var names = ((p.desktopEntry || "") + " " + (p.identity || "")).toLowerCase()
            .split(/\s+/).filter(function (w) { return w.length >= 3 && w !== "mozilla"; });
        if (names.length === 0)
            return;
        var title = (p.trackTitle || "").toLowerCase();
        var best = null, bestScore = 0;
        var tl = Hyprland.toplevels.values;
        for (var i = 0; i < tl.length; i++) {
            var o = tl[i] ? tl[i].lastIpcObject : null;
            if (!o || !o.address)
                continue;
            var cls = String(o["class"] || o.initialClass || "").toLowerCase();
            if (!cls || !names.some(function (n) { return cls === n || cls.indexOf(n) === 0 || n.indexOf(cls) === 0; }))
                continue;
            var score = 1 + (title.length > 0 && String(o.title || "").toLowerCase().indexOf(title) >= 0 ? 2 : 0);
            if (score > bestScore) { best = tl[i]; bestScore = score; }
        }
        if (!best || best.activated)
            return;
        var addr = String(best.lastIpcObject.address);
        if (addr.indexOf("0x") !== 0)
            addr = "0x" + addr;
        Quickshell.execDetached(["hyprctl", "dispatch", "hl.dsp.focus({ window = \"address:" + addr + "\" })"]);
    }

    /** Ombre de [[mediaCard]], à part derrière elle (comme celle de la carte Wi-Fi) : un calque MultiEffect sur la carte
     *  redessinait tout son contenu depuis une texture, d'où la pochette et le texte flous / pixelisés. */
    RectangularShadow {
        x: mediaCard.x
        y: mediaCard.y
        width: mediaCard.width
        height: mediaCard.height
        radius: mediaCard.radius
        visible: mediaCard.visible
        opacity: mediaCard.opacity
        scale: mediaCard.scale
        transformOrigin: Item.TopRight
        // Verre liquide : même ombre que CardFrame (portée plus haute et plus large, décalée selon la place sur l'écran) + ombre de contact.
        readonly property real side: Ui.lightSide(pill.x + mediaCard.x + mediaCard.width / 2, pill.screenW)
        offset: Qt.vector2d(Ui.liquid ? -3 * side * pill.s : 0, (Ui.liquid ? 9 : 6) * pill.s)
        blur: (Ui.liquid ? 30 : 22) * pill.s
        color: Qt.rgba(0, 0, 0, Theme.shadowOpacity * (Ui.liquid ? 0.8 : 1))
    }
    RectangularShadow {
        x: mediaCard.x
        y: mediaCard.y
        width: mediaCard.width
        height: mediaCard.height
        radius: mediaCard.radius
        visible: mediaCard.visible && Ui.liquid
        opacity: mediaCard.opacity
        scale: mediaCard.scale
        transformOrigin: Item.TopRight
        readonly property real side: Ui.lightSide(pill.x + mediaCard.x + mediaCard.width / 2, pill.screenW)
        offset: Qt.vector2d(-1 * side * pill.s, 2 * pill.s)
        blur: 8 * pill.s
        color: Qt.rgba(0, 0, 0, Theme.shadowOpacity * 0.55)
    }

    MediaCard { id: mediaCard; host: pill; bubble: mediaBubble; peekTimer: mediaPeekTimer }

    /**
     * État du transfert Jellyfin (plus de bulle ronde : tout passe par la capsule jellyInfoBubble, à l'extrémité gauche de
     * l'écran). Visible pendant un envoi, mais aussi tant que des fichiers sont en échec (quarantaine).
     */
    QtObject {
        id: jellyBubble
        readonly property int failures: Jellysync.quarantine.length
        readonly property bool rawShown: pill.showJellysync && !pill.fullscreenMon && (Jellysync.active || failures > 0)
        readonly property bool shown: rawShown
        readonly property real x: jellyInfoBubble.x
        readonly property real width: jellyInfoBubble.width
    }

    RecBubble { id: recBubble; host: pill; recTime: rest.stripFaceItem.recTime }

    /** Moins de 5 minutes avant la fin de TOUTE la file : décompte affiché
     *  dans la bulle Jellysync ("4 min", puis "0:47" à la seconde pendant la
     *  dernière minute — voir JellyEtaBubble). */
    JellyEtaBubble {
        id: jellyEta
        active: jellyBubble.shown && !Jellysync.paused
        estSec: {
            var sp = Jellysync.current ? Jellysync.speedMBps(Jellysync.current.speed) : 0;
            return sp > 0 ? (pill.jellyRemainingGb + Jellysync.queueTotalGb) * 1024 / sp : 0;
        }
    }

    /** Transfert Jellyfin : capsule à l'extrémité gauche de l'écran avec l'icône, le débit ↑, le % envoyé et,
     *  sous 5 min, le décompte de fin ; « N échecs » quand seuls des échecs restent. Survol = carte du transfert, clic =
     *  l'épingle (ou ouvre les échecs), clic molette = pause / reprise. */
    /** Bilan de fin de file : la capsule reste 10 s avec « 3 fichiers · 8,4 Go · 12 min » (données de jellysync-session). */
    property bool jellySummaryOn: false
    property real jellyRunStart: 0
    Timer { id: jellySummaryTimer; interval: 10000; onTriggered: pill.jellySummaryOn = false }
    Connections {
        target: Jellysync
        function onActiveChanged() {
            if (Jellysync.active) {
                pill.jellySummaryOn = false;
                pill.jellyRunStart = Date.now() / 1000;
            } else if (Jellysync.sessionCount > 0 && Jellysync.sessionStart >= pill.jellyRunStart - 120) {
                pill.jellySummaryOn = true;
                jellySummaryTimer.restart();
            }
        }
    }
    readonly property string jellySummaryText: {
        var n = Jellysync.sessionCount, gb = Jellysync.sessionBytes / 1073741824;
        var min = Math.max(1, Math.round((Date.now() / 1000 - Jellysync.sessionStart) / 60));
        return n + (n > 1 ? " fichiers · " : " fichier · ") + (gb >= 10 ? gb.toFixed(0) : gb.toFixed(1).replace(".", ",")) + " Go · " + min + " min";
    }
    readonly property bool jellySummaryShown: pill.jellySummaryOn && !Jellysync.active

    JellyInfoBubble { id: jellyInfoBubble; host: pill; bubble: jellyBubble; eta: jellyEta }

    // Bulles de l'île : voir components/IslandBubbles.qml (placement et bulles de la chaîne).
    IslandBubbles {
        id: bubbleLayer; host: pill; width: pill.width; height: pill.height
        opacity: pill.osdFade
    }
    readonly property var copyBubble: bubbleLayer.copyBubbleItem
    readonly property var dlBubble: bubbleLayer.dlBubbleItem
    readonly property var extractBubble: bubbleLayer.extractBubbleItem
    readonly property var netSpeedBubble: bubbleLayer.netSpeedBubbleItem
    readonly property var stackBubble: bubbleLayer.stackBubbleItem
    readonly property var torBubble: bubbleLayer.torBubbleItem
    readonly property var watchBubble: bubbleLayer.watchBubbleItem
    property alias dlPanelOn: bubbleLayer.dlPanelOn
    property alias flowHasRow2: bubbleLayer.flowHasRow2
    function flowItem(id) { return bubbleLayer.flowItem(id); }
    property alias flowLEnd: bubbleLayer.flowLEnd
    function flowRow(id) { return bubbleLayer.flowRow(id); }
    function flowX(id) { return bubbleLayer.flowX(id); }
    property alias rEndUpd: bubbleLayer.rEndUpd
    property alias screenW: bubbleLayer.screenW
    property alias stackDys: bubbleLayer.stackDys
    property alias stackIds: bubbleLayer.stackIds
    property alias stackOpen: bubbleLayer.stackOpen
    property alias stacked: bubbleLayer.stacked
    readonly property Item netSpeedItem: netSpeedBubble
    /** Une fenêtre de cet écran passe sous la bulle de débit : la bulle s'efface et laisse passer clics et survol
     *  (sinon elle recouvre les boutons d'extensions / le menu en haut à droite du navigateur). */
    property bool netCovered: false
    property int _netFree: 0
    property real netCoverStrip: 0
    readonly property bool netWanted: !pill.fullscreenMon && Flags.netSpeedOn && (!pill.stripBar || Flags.stripNetSpeed) && NetSpeed.iface.length > 0
    function updateNetCovered() {
        if (!Flags.netAvoidWindows || !pill.netWanted) { pill.netCovered = false; return; }
        // Carte ouverte (survol en cours) : on ne change rien, sinon elle se refermerait sous le pointeur.
        if (netSpeedBubble.open) return;
        var mon = null, ms = Hyprland.monitors.values;
        for (var i = 0; i < ms.length; i++)
            if (ms[i] && ms[i].name === pill.screenName) { mon = ms[i].lastIpcObject; break; }
        if (!mon) return;
        var ws = mon.activeWorkspace ? mon.activeWorkspace.id : -1;
        var sp = mon.specialWorkspace ? mon.specialWorkspace.id : 0;
        var p0 = netSpeedBubble.mapToItem(null, 0, 0);
        var bx = mon.x + p0.x, by = mon.y + p0.y, bw = netSpeedBubble.width, bh = netSpeedBubble.height;
        var hit = false, strip = bh, tl = Hyprland.toplevels.values;
        for (var k = 0; k < tl.length; k++) {
            var o = tl[k] ? tl[k].lastIpcObject : null;
            if (!o || !o.at || !o.size || o.hidden || o.mapped === false) continue;
            var wid = o.workspace ? o.workspace.id : null;
            if (wid === null || (wid !== ws && (sp === 0 || wid !== sp))) continue;
            if (o.at[0] < bx + bw && o.at[0] + o.size[0] > bx && o.at[1] < by + bh && o.at[1] + o.size[1] > by) {
                hit = true;
                strip = Math.min(strip, Math.max(0, o.at[1] - by));
            }
        }
        // Fenêtre vue : tout de suite. Plus de fenêtre : seulement après 3 relevés de suite (le rafraîchissement
        // d'Hyprland vide parfois la liste un instant, ce qui ouvrait la carte sous le pointeur).
        if (hit) { pill._netFree = 0; pill.netCoverStrip = strip; pill.netCovered = true; }
        else if (++pill._netFree >= 3) { pill.netCovered = false; }
    }
    Timer {
        interval: 800
        repeat: true
        running: Flags.netAvoidWindows && pill.netWanted
        triggeredOnStart: true
        onTriggered: { Hyprland.refreshToplevels(); pill.updateNetCovered(); }
    }
    /** Bulles d'activité qui restent affichées pendant le repli de l'île (survol possible sans la faire sortir) : voir Capsule.keepOnHide et le masque d'entrée de shell.qml. */
    readonly property var keepItems: [dlBubble, torBubble, copyBubble, extractBubble, stackBubble, jellyInfoBubble]
    /** Alerte pluie : singleton à instancier (notification seulement). */
    readonly property int rainIn: RainAlert.rainIn

        /**
     * Survoler [[jellyInfoBubble]] révèle le détail du transfert, même famille
     * que wifiCard/mediaCard (carte, minuterie de persistance pour
     * l'écart capsule/carte).
     */
    /** Bulle Jellysync (+ carte de transfert) : affichée. L'icône Jellysync
     *  de la rangée de survol reste retirée (showJellyGlance). */
    readonly property bool showJellysync: true
    readonly property bool showJellyGlance: false
    /** Carte "Nommer l'enregistrement" et aperçu de capture : seulement sur
     *  l'écran concerné. */
    /** Couleur du débit Jellysync, échelle FIXE : rouge vers 1 Mo/s,
     *  orange vers 3 Mo/s, vert dès 5 Mo/s, puis cyan au-delà de 6 Mo/s
     *  (fondu 5,5 → 6 pour ne pas papillonner autour du seuil), en dégradé
     *  continu. Rouge en pause. Partagée par l'anneau de la bulle et la
     *  barre de progression de la carte. */
    readonly property real jellySpeedNow: Jellysync.speedNow
    readonly property real jellySpeedFrac: Math.max(0, Math.min(1, (jellySpeedNow - 1) / 4))
    function jellyMix(a, b, k) { return Qt.rgba(a.r + (b.r - a.r) * k, a.g + (b.g - a.g) * k, a.b + (b.b - a.b) * k, 1); }
    readonly property color jellySpeedColor: Jellysync.paused ? Theme.stateBad
        : jellySpeedNow >= 5.5 ? jellyMix(Theme.stateGood, Theme.stateFast, Math.min(1, (jellySpeedNow - 5.5) * 2))
        : (jellySpeedFrac < 0.5 ? jellyMix(Theme.stateBad, Theme.stateMid, jellySpeedFrac * 2)
                                : jellyMix(Theme.stateMid, Theme.stateGood, (jellySpeedFrac - 0.5) * 2))
    readonly property bool recRenameOpen: ScreenRec.renamePending.length > 0 && ScreenRec.renameMon === screenName
    /** Aperçu de capture dans la pilule : s'ouvre avec Shot (cet écran), se referme avec lui. */
    readonly property bool shotInIsland: Shot.previewOpen && Shot.mon === screenName && !ScreenShare.active
    onShotInIslandChanged: {
        if (shotInIsland) { if (surface !== "apercu") pill.requestSurface("apercu"); }
        else if (surface === "apercu") pill.requestClose();
    }
    readonly property bool clipCardHere: ClipSmart.open && monFocused && !ScreenShare.active
    /** Bulles qui n'ont de sens que sur un écran : celui qui a le focus. */
    readonly property bool monFocusedOrOnly: monFocused || Quickshell.screens.length <= 1
    /** Demande de mot de passe polkit (AuthAgent) : sur l'écran qui avait le
     *  focus au moment de la demande. */
    readonly property bool authOpen: AuthAgent.active && (AuthAgent.mon === "" ? monFocused : AuthAgent.mon === screenName)
    /** Clé USB chiffrée branchée et verrouillée (UsbKey) : carte de déverrouillage. */
    /** Menu Arch (dock › logo Arch) : GitHub, Saveconfig, clé USB, mises à jour ; l'île devient la carte. */
    readonly property bool archMenuHere: ArchMenu.open && (ArchMenu.mon === "" ? monFocused : ArchMenu.mon === screenName) && !ScreenShare.active && !authOpen
    readonly property bool usbUnlockHere: UsbKey.prompt && monFocused && !authOpen
    /** Demande du trousseau GNOME (Keyring) : carte de saisie dans l'île, sur l'écran qui avait le focus à la demande. */
    readonly property bool keyringHere: Keyring.active && (Keyring.mon === "" ? monFocused : Keyring.mon === screenName) && !authOpen
    /** Compte à rebours avant extinction / redémarrage (PowerCountdown) : carte au centre, sur l'écran qui avait le focus. */
    readonly property bool powerHere: PowerCountdown.active && (PowerCountdown.mon === "" ? monFocused : PowerCountdown.mon === screenName)
    /** Confirmation « Tout vider ? » (WipeConfirm) : carte Oui / Non, sur l'écran qui avait le focus. */
    readonly property bool wipeHere: WipeConfirm.active && (WipeConfirm.mon === "" ? monFocused : WipeConfirm.mon === screenName)
    function fmtRecSize(b) {
        if (b < 1e6) return Math.round(b / 1e3) + " ko";
        if (b < 1e9) return Math.round(b / 1e6) + " Mo";
        return (b / 1e9).toFixed(2).replace(".", ",") + " Go";
    }
    readonly property bool jellyHoverActive: jellyCard.hoverOn || jellyInfoBubble.hoverOn
    property bool jellyCardOpen: false
    /** Clic sur la bulle : la carte reste ouverte (même souris partie)
     *  jusqu'à un nouveau clic. */
    property bool jellyCardPinned: false
    /** Bouton "Plus" de la carte de transfert : carte plus large + panneau
     *  (reste à envoyer, fin estimée, total du jour, puis onglets File /
     *  Historique / Quarantaine). */
    property bool jellyCardExpanded: false
    readonly property real jellyRemainingGb: Jellysync.current
        ? Math.max(0, (Jellysync.current.totalGb || 0) - (Jellysync.current.doneGb || 0)) : 0
    readonly property int jellyTodayCount: {
        var d = new Date(), day = d.getFullYear() + "-" + ("0" + (d.getMonth() + 1)).slice(-2) + "-" + ("0" + d.getDate()).slice(-2);
        var n = 0, h = Jellysync.history || [];
        for (var i = 0; i < h.length; i++)
            if (h[i] && h[i].ok && String(h[i].ts || "").slice(0, 10) === day) n++;
        return n;
    }
    readonly property bool jellyCardVisible: (jellyCardOpen || jellyCardPinned) && jellyBubble.rawShown && Jellysync.active
    Connections {
        target: Jellysync
        function onActiveChanged() {
            if (!Jellysync.active)
                pill.jellyCardPinned = false;
        }
    }
    /** Onglet affiché par la fenêtre [[JellyHistory]] : "history" ou "queue". */
    property string jellyHistTab: "queue"
    /** Ouverte depuis la capsule du débit : la carte s'y déplie sur place (comme le débit Internet) au lieu d'un volet détaché. */
    property bool jellyFromInfo: false
    Timer { id: jellyFromInfoReset; interval: 260; onTriggered: pill.jellyFromInfo = false }
    onJellyCardVisibleChanged: if (!jellyCardVisible) jellyFromInfoReset.restart(); else jellyFromInfoReset.stop()
    onJellyHoverActiveChanged: {
        // Ouverte au survol de la capsule : directement avec tous les détails (reste à envoyer, fin estimée, total du jour,
        // file et historique) ; le bouton du panneau les replie.
        if (jellyHoverActive && !jellyCardVisible)
            jellyFromInfo = true;
        if (jellyHoverActive) {
            jellyCardCloseTimer.stop();
            jellyCardOpen = true;
        } else {
            jellyCardCloseTimer.restart();
        }
    }
    Timer {
        id: jellyCardCloseTimer
        interval: 220
        onTriggered: pill.jellyCardOpen = false
    }

    JellyCard { id: jellyCard; host: pill; bubble: jellyInfoBubble }

    BatteryAlertCard { id: batteryAlert; host: pill }

    JellyChooserCard { id: jellyChooser; host: pill }

    RecRenameCard { id: recRenameCard; host: pill }

    /** Mot de passe polkit (pkexec, Flatpak…) : l'île elle-même se transforme en carte (mode « auth »,
     *  comme le toast d'une notification), au-dessus de tout le reste ; pas de carte flottante. */
    AuthCard {
        id: authCard
        z: 10
        s: pill.s
        chrome: false
        shown: pill.mode === "auth"
        anchors.horizontalCenter: parent.horizontalCenter
        y: 0
        opacity: pill.mode === "auth" ? Math.pow(pill.morphCloseness, 1.3) : 0
        visible: opacity > 0.01
        Behavior on opacity { NumberAnimation { duration: Motion.standard; easing.type: Motion.easeStandard } }
    }

    /** Menu Arch (Material 3) : l'île elle-même devient la carte (mode « archmenu »). */
    ArchMenuCard {
        id: archMenuCard
        z: 10
        s: pill.s
        chrome: false
        shown: pill.mode === "archmenu"
        anchors.horizontalCenter: parent.horizontalCenter
        y: 0
        opacity: pill.mode === "archmenu" ? Math.pow(pill.morphCloseness, 1.3) : 0
        visible: opacity > 0.01
        Behavior on opacity { NumberAnimation { duration: Motion.standard; easing.type: Motion.easeStandard } }
    }

    /** Clé USB chiffrée verrouillée (UsbKey) : phrase de passe dans l'île (l'île elle-même devient la carte, mode « usbunlock »). */
    UsbUnlockCard {
        id: usbUnlockCard
        z: 10
        s: pill.s
        shown: pill.usbUnlockHere
        anchors.horizontalCenter: parent.horizontalCenter
        chrome: false
        y: 0
        opacity: pill.mode === "usbunlock" ? Math.pow(pill.morphCloseness, 1.3) : 0
        visible: opacity > 0.01
        Behavior on opacity { NumberAnimation { duration: Motion.standard; easing.type: Motion.easeStandard } }
    }

    /** Trousseau GNOME (gnome-keyring) : mot de passe ou confirmation, dans l'île au lieu de la fenêtre GTK. */
    KeyringCard {
        id: keyringCard
        z: 10
        s: pill.s
        chrome: false
        shown: pill.mode === "keyring"
        anchors.horizontalCenter: parent.horizontalCenter
        y: 0
        opacity: pill.mode === "keyring" ? Math.pow(pill.morphCloseness, 1.3) : 0
        visible: opacity > 0.01
        Behavior on opacity { NumberAnimation { duration: Motion.standard; easing.type: Motion.easeStandard } }
    }

    /** Compte à rebours avant extinction / redémarrage : capsule qui sort de l'île, n'importe quelle touche annule. */
    PowerCountdownCard {
        id: powerCard
        z: 11
        s: pill.s
        chrome: false
        scale: 1
        shown: pill.mode === "powercount"
        anchors.horizontalCenter: parent.horizontalCenter
        y: 4 * pill.s
        opacity: pill.mode === "powercount" ? Math.pow(pill.morphCloseness, 1.3) : 0
        visible: opacity > 0.01
        Behavior on opacity { NumberAnimation { duration: Motion.standard; easing.type: Motion.easeStandard } }
    }

    /** Confirmation avant de vider presse-papiers + corbeille : capsule Oui / Non qui sort de l'île. */
    WipeConfirmCard {
        id: wipeCard
        z: 11
        s: pill.s
        chrome: false
        scale: 1
        shown: pill.mode === "wipeconfirm"
        anchors.horizontalCenter: parent.horizontalCenter
        y: 4 * pill.s
        opacity: pill.mode === "wipeconfirm" ? Math.pow(pill.morphCloseness, 1.3) : 0
        visible: opacity > 0.01
        Behavior on opacity { NumberAnimation { duration: Motion.standard; easing.type: Motion.easeStandard } }
    }

    /** Presse-papier intelligent (ClipSmart) : couleur, lien ou IP copiés ; ses confirmations brèves (« lien copié ») sont de vraies notifications de l'île (ClipSmart.snack). */
    ClipCard {
        id: clipCard
        z: 10
        s: pill.s
        chrome: false
        shown: pill.mode === "clip"
        anchors.horizontalCenter: parent.horizontalCenter
        y: 0
        opacity: pill.mode === "clip" ? Math.pow(pill.morphCloseness, 1.3) : 0
        visible: opacity > 0.01
        Behavior on opacity { NumberAnimation { duration: Motion.standard; easing.type: Motion.easeStandard } }
    }

    /**
     * Une tuile de réglage rapide : badge d'icône, titre, ligne d'état,
     * clic gauche pour agir (ouvrir une surface ou basculer un état), clic
     * droit pour le geste secondaire quand il existe. Partagée par toutes les
     * tuiles de [[wifiCard]] pour que les rangées wifi/bluetooth/sunset/veille
     * forment un ensemble cohérent plutôt que quatre rectangles bricolés
     * séparément.
     */
    // ── Tuiles de la carte wifi : liste configurable ─────────────────────
    readonly property var tileKnown: ["wifi", "bt", "energy", "display", "camera", "profil", "mic", "dnd", "presentation"]
    /** Ordre enregistré, complété par les tuiles connues absentes. */
    readonly property var tileAll: {
        var o = Flags.tileOrder.split(",").filter(function (x) { return pill.tileKnown.indexOf(x) >= 0; });
        for (var i = 0; i < pill.tileKnown.length; i++) if (o.indexOf(pill.tileKnown[i]) < 0) {
            // La tuile Profil s'installe juste après Caméra la première fois.
            if (pill.tileKnown[i] === "profil" && o.indexOf("camera") >= 0) o.splice(o.indexOf("camera") + 1, 0, "profil");
            else o.push(pill.tileKnown[i]);
        }
        return o;
    }
    readonly property var tileHiddenList: Flags.tileHidden.length ? Flags.tileHidden.split(",") : []
    readonly property var tileVisible: tileAll.filter(function (x) { return pill.tileHiddenList.indexOf(x) < 0; })
    readonly property int tileCols: Flags.tileCols === 3 ? 3 : 2
    /** Première rangée toujours visible, le reste dans « Plus de réglages ». */
    readonly property var tileMain: tileVisible.slice(0, tileCols)
    readonly property var tileMore: tileVisible.slice(tileCols)
    property bool tileEdit: false
    function tileComp(id) {
        switch (id) {
        case "wifi": return tc_wifi; case "bt": return tc_bt; case "energy": return tc_energy;
        case "display": return tc_display;
        case "camera": return tc_camera; case "profil": return tc_profil; case "mic": return tc_mic; case "dnd": return tc_dnd; case "presentation": return tc_presentation;
        case "nuit": return tc_nuit; case "veille": return tc_veille; case "verrou": return tc_verrou;
        }
        return null;
    }
    function tileMove(id, to) {
        var o = tileAll.slice(), from = o.indexOf(id);
        if (from < 0) return;
        o.splice(from, 1);
        o.splice(Math.max(0, Math.min(o.length, to)), 0, id);
        Flags.tileOrder = o.join(",");
    }
    function tileToggleHidden(id) {
        var h = tileHiddenList.slice(), i = h.indexOf(id);
        if (i >= 0) h.splice(i, 1); else h.push(id);
        Flags.tileHidden = h.join(",");
    }

    /** Emplacement d'une tuile dans une grille ; en mode Modifier : glisser
     *  pour déplacer, œil pour masquer. */
    Component { id: tc_wifi
        QuickTile {
            host: pill
            id: wifiQuickTile
            width: parent ? parent.width : 0
            wifiIcon: true
            wifiLevel: pill.wifiLevel
            on: pill.wifiOn
            // Une seule ligne, sans le mot « Wi-Fi » : le nom du réseau (SSID), « Désactivé » ou « Aucune connexion ».
            // Le nom du réseau (SSID) à la place du mot « Wi-Fi », « Désactivé » ou « Aucune connexion ».
            title: compact ? (pill.wifiOn && pill.wifiActive ? (pill.wifiActive.name || "Connecté") : "Wi-Fi")
                : pill.ccV2 ? (!pill.wifiOn ? "Wi-Fi" : (pill.wifiActive ? (pill.wifiActive.name || "Connecté") : "Aucune connexion"))
                : (!pill.wifiOn ? "Désactivé" : (pill.wifiActive ? (pill.wifiActive.name || "Connecté") : "Aucune connexion"))
            subtitle: ""
            /** Force un nouveau scan nmcli sans passer par la sous-page
             *  (voir pill.rescanWifi) : utile pour retrouver un réseau
             *  qui vient d'apparaître sans ouvrir la liste complète. */
            holdable: true
            onActivated: pill.expandFrom(wifiQuickTile, "wifi")
            onHeld: pill.expandFrom(wifiQuickTile, "wifiinfo")
            /** Clic droit ici (dans la carte déjà ouverte) : détail
             *  technique de la connexion ([[WifiInfo]]), même geste
             *  que le clic sur l'icône batterie ouvrant
             *  [[BatterySurface]] — une vue de base, pas une sous-page
             *  de réglages. Le toggle radio reste sur le clic droit
             *  de [[wifiBubble]], disponible dès le survol sans
             *  ouvrir la carte. */
            onAltActivated: pill.setWifiCardView("wifiinfo")
        }
    }
    Component { id: tc_bt
        QuickTile {
            id: btQuickTile
            host: pill
            width: parent ? parent.width : 0
            glyph: pill.btOn ? "bluetooth" : "bluetooth-off"
            on: pill.btOn
            // Une seule ligne, sans le mot « Bluetooth » : « Désactivé », ou le nom de l'appareil connecté (« Aucun appareil » sinon).
            title: compact ? (pill.btOn && pill.btConnected ? pill.btLabel : "Bluetooth")
                : pill.ccV2 ? "Bluetooth" : (!pill.btOn ? "Désactivé" : (pill.btConnected ? pill.btLabel : "Aucun appareil"))
            subtitle: pill.ccV2 ? (!pill.btOn ? "" : (pill.btConnected ? pill.btLabel : "Activé")) : ""
            holdable: true
            onActivated: pill.expandFrom(btQuickTile, "bt")
            onHeld: pill.expandFrom(btQuickTile, "bt")
            onAltActivated: { if (pill.btAdapter) pill.btAdapter.enabled = !pill.btAdapter.enabled; }
        }
    }
    Component { id: tc_energy
        QuickTile {
            host: pill
            width: parent ? parent.width : 0
            glyph: Energy.glyph
            on: Energy.profile !== "balanced"
            title: "Énergie"
            subtitle: Energy.label
            onActivated: Energy.next()
        }
    }
    Component { id: tc_display
        QuickTile {
            host: pill
            width: parent ? parent.width : 0
            glyph: "monitor"
            on: false
            title: "Affichage"
            subtitle: "Étendre l'écran"
            onActivated: wifiCard.extendDisplayProcRef.running = true
        }
    }
    Component { id: tc_camera
        QuickTile {
            host: pill
            width: parent ? parent.width : 0
            glyph: Camera.enabled ? "webcam" : "webcam-off"
            on: Camera.enabled
            title: "Caméra"
            subtitle: Camera.toggling ? "…" : (Camera.enabled ? "Activé" : "Désactivé")
            onActivated: Camera.toggle()
        }
    }
    Component { id: tc_profil
        QuickTile {
            host: pill
            width: parent ? parent.width : 0
            glyph: Modes.info(Modes.current).icon
            on: Modes.current !== "normal"
            title: "Mode"
            subtitle: Modes.info(Modes.current).label
            // Clic : mode suivant (Normal, Travail, Film, Nuit) avec annonce dans l'île ; clic droit : retour à Normal.
            onActivated: Modes.next()
            onAltActivated: Modes.apply("normal")
        }
    }
    Component { id: tc_mic
        QuickTile {
            host: pill
            width: parent ? parent.width : 0
            glyph: pill.micMuted ? "mic-off" : "mic"
            on: !pill.micMuted
            title: "Microphone"
            subtitle: pill.micMuted ? "Désactivé" : "Activé"
            onActivated: { if (pill.micSource && pill.micSource.audio) pill.micSource.audio.muted = !pill.micSource.audio.muted; }
        }
    }
    Component { id: tc_dnd
        QuickTile {
            host: pill
            width: parent ? parent.width : 0
            // Cloche barrée quand le silence est actif, cloche normale sinon.
            glyph: Flags.dnd ? "dnd" : "bell"
            on: Flags.dnd
            // Titre court pour tenir en entier dans la tuile (le nom complet est dans l'infobulle des réglages).
            title: "Silence"
            subtitle: Flags.dnd ? (Flags.dndUntil > 0 ? "Jusqu'à " + Qt.formatTime(new Date(Flags.dndUntil), "HH:mm") : "Actif") : (pill.ccV2 ? "" : "Désactivé")
            onActivated: Flags.dnd = !Flags.dnd
            // Clic droit : silence pour une durée (surfaces/DndSurface.qml).
            onAltActivated: pill.setWifiCardView("dnd")
        }
    }

    Component { id: tc_presentation
        QuickTile {
            host: pill
            width: parent ? parent.width : 0
            glyph: "tv"
            on: Presentation.on
            title: "Présentation"
            subtitle: Presentation.on ? "Actif" : "Désactivé"
            // Ne pas déranger + écran éveillé pendant un partage ; les réglages d'avant reviennent à l'arrêt.
            onActivated: Presentation.toggle()
        }
    }
    Component { id: tc_nuit
        QuickTile {
            host: pill
            width: parent ? parent.width : 0
            glyph: "moon"
            on: NightLight.warmNow
            title: pill.ccV2 ? "Filtre de nuit" : "Nuit"
            subtitle: (pill.ccV2 && NightLight.warmNow && Flags.nightLightMode === "scheduled") ? "Jusqu'à " + NightLight.hhmm(Flags.nightLightOffMin) : (NightLight.warmNow ? "Actif" : (pill.ccV2 ? "" : "Désactivé"))
            onActivated: NightLight.toggleNow()
            onAltActivated: pill.setWifiCardView("hyprsunset")
        }
    }
    Component { id: tc_veille
        QuickTile {
            host: pill
            width: parent ? parent.width : 0
            glyph: Flags.keepAwake ? "eye" : "eye-slash"
            on: Flags.keepAwake
            title: "Veille"
            subtitle: Flags.keepAwake ? "Écran éveillé" : "Normale"
            onActivated: Flags.keepAwake = !Flags.keepAwake
        }
    }
    Component { id: tc_verrou
        QuickTile {
            host: pill
            width: parent ? parent.width : 0
            glyph: "lock"
            on: false
            title: "Verrouiller"
            subtitle: "Écran"
            onActivated: { Quickshell.execDetached([Config.hyprPath("scripts", "lock.sh")]); pill.wifiCardOpen = false; }
        }
    }
    // ── Centre de contrôle : contrôles posés sur la grille (voir ccView dans wifiCard) ──
    /** La carte suit la grille du Centre de contrôle dès qu'une disposition est enregistrée (vide = carte d'origine). */
    readonly property bool ccOn: Flags.ccLayout.length > 0 || CcLayout.liveSide !== "" || pill.v2
    /** Composant réel d'un contrôle du Centre de contrôle. */
    function ccComp(id) {
        var t = CcLayout.typeOf(id);
        if (t === "tile") return tileComp(id);
        if (t === "icon") return ccIconComp(id);
        if (id === "brightness") return ccBrightC;
        if (id === "volume") return ccVolumeC;
        if (t === "notif") return ccNotifC;
        if (t === "cal") return ccCalC;
        if (t === "blk") return id === "bk_home" ? ccHomeC : id === "bk_sys" ? ccSysC : id === "bk_xfer" ? ccXferC : ccClipC;
        if (t === "fold") return ccFoldC;
        return null;
    }
    /** Tuiles qui ne sont pas posées sur la grille : elles restent accessibles en dépliant la carte. */
    readonly property var ccSpare: CcLayout.order.filter(function (id) { return CcLayout.typeOf(id) === "tile" && !CcLayout.liveHas(id) && !CcLayout.liveIsHidden(id); })
    property bool ccBrightDrag: false
    property bool ccVolDrag: false
    property Item ccBrightItem: null
    readonly property bool ccDragging: ccBrightDrag || ccVolDrag

    // Icônes rapides du Centre de contrôle (les mêmes que la rangée d'en-tête, une par contrôle).
    function ccIconComp(id) {
        switch (id) {
        case "hnuit": return ccHNuit; case "hveille": return ccHVeille; case "hbatt": return ccHBatt;
        case "hmon": return ccHMon; case "hcog": return ccHCog; case "hpower": return ccHPower;
        }
        return null;
    }
    Component { id: ccHNuit
        Item { HeaderIconBtn { host: pill
            anchors.centerIn: parent
            glyph: "moon"
            active: NightLight.warmNow
            tip: NightLight.warmNow ? "Filtre de nuit actif · clic : couper · clic droit : réglages" : "Filtre de nuit · clic : allumer · clic droit : réglages"
            onActivated: NightLight.toggleNow()
            onAltActivated: pill.setWifiCardView("hyprsunset")
        } }
    }
    Component { id: ccHVeille
        Item { HeaderIconBtn { host: pill
            anchors.centerIn: parent
            glyph: Flags.keepAwake ? "eye" : "eye-slash"
            active: Flags.keepAwake
            tip: Flags.keepAwake ? "Écran maintenu éveillé · clic : laisser se mettre en veille" : "Veille normale · clic : garder l'écran éveillé"
            onActivated: Flags.keepAwake = !Flags.keepAwake
        } }
    }
    Component { id: ccHBatt
        CcBatteryIcon { host: pill }
    }
    Component { id: ccHMon
        Item { HeaderIconBtn { host: pill; anchors.centerIn: parent; glyph: "monitor"; tip: "Moniteur système"; onActivated: pill.setWifiCardView("sysmon") } }
    }
    Component { id: ccHCog
        Item { HeaderIconBtn { host: pill
            anchors.centerIn: parent
            glyph: "cog"
            iconSize: 17
            tip: "Réglages"
            onActivated: { IleBus.call("settings"); pill.setWifiCardView(""); }
        } }
    }
    Component { id: ccHPower
        Item { HeaderIconBtn { host: pill; anchors.centerIn: parent; glyph: "shutdown"; iconSize: 17; tip: "Alimentation"; onActivated: pill.setWifiCardView("power") } }
    }
    Component { id: ccBrightC
        LongSliderTile { host: pill
            id: ccBright
            width: parent ? parent.width : 0
            fixedH: parent ? parent.height : 0
            vertical: parent ? parent.width < parent.height * 0.75 : false
            visible: Backlight.present
            glyph: "sun"
            title: pill.ccV2 ? "Luminosité" : "Écran"
            pillStyle: Flags.ccPillSliders && !pill.ccV2
            chevron: true
            onChevronClicked: { IleBus.call("settingsPage", ["ecrans"]); pill.setWifiCardView(""); }
            value: Backlight.brightness
            onMoved: (v) => Devices.setBacklight(Math.round(v * 100))
            onDraggingChanged: { if (dragging) pill.ccBrightItem = ccBright; pill.ccBrightDrag = dragging; }
            Component.onDestruction: { if (pill.ccBrightItem === ccBright) { pill.ccBrightItem = null; pill.ccBrightDrag = false; } }
        }
    }
    Component { id: ccVolumeC
        LongSliderTile { host: pill
            width: parent ? parent.width : 0
            fixedH: parent ? parent.height : 0
            vertical: parent ? parent.width < parent.height * 0.75 : false
            visible: pill.audioSink !== null
            title: pill.ccV2 ? "Volume" : "Son"
            pillStyle: Flags.ccPillSliders && !pill.ccV2
            chevron: AudioApps.apps.length > 0 || Flags.ccPillSliders || pill.ccV2
            chevronDim: AudioApps.apps.length === 0
            chevronOpen: Flags.appVolOpen
            onChevronClicked: Flags.appVolOpen = !Flags.appVolOpen
            glyph: pill.audioMuted ? "speaker-off" : "speaker"
            on: !pill.audioMuted && pill.audioVolume >= 0.005
            value: pill.audioVolume
            onIconClicked: Quickshell.execDetached([Quickshell.env("HOME") + "/.config/Scripts/system/appareils/toggle_output_mute.sh"])
            onMoved: (v) => { if (pill.audioSink && pill.audioSink.audio) { pill.audioSink.audio.muted = false; pill.audioSink.audio.volume = v; } }
            onDraggingChanged: pill.ccVolDrag = dragging
            Component.onDestruction: { if (dragging) pill.ccVolDrag = false; }
        }
    }
    // Pli « Plus de réglages » : une flèche seule, qui replie / déplie les tuiles non posées juste en dessous.
    Component { id: ccFoldC
        Item {
            GlyphIcon {
                anchors.centerIn: parent
                width: 12 * pill.s
                height: 12 * pill.s
                name: pill.moreSettingsOpen ? "chevron-up" : "chevron-down"
                color: ccFoldArea.containsMouse ? Theme.cream : Theme.subtle
                stroke: 1.8
            }
            MouseArea {
                id: ccFoldArea
                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: pill.moreSettingsOpen = !pill.moreSettingsOpen
            }
        }
    }
    Component { id: ccNotifC
        NotifPanel { host: pill
            width: parent ? parent.width : 0
            height: parent ? parent.height : 0
            // La case se réduit au contenu (ccView) : la liste se règle sur la hauteur maximale de la case, pas sur la hauteur réduite.
            listMax: Math.max(40 * pill.s, Math.max(parent ? parent.height : 0, pill.ccNotifMaxPx) - 44 * pill.s)
        }
    }

    /**
     * Dynamic V2 : bloc « Calendrier » du centre de contrôle, SÉPARÉ des notifications. Il montre le jour, la date et ce qui est
     * prévu aujourd'hui (férié ou événements) ; un clic l'ouvre dans l'île comme le bloc Notifications ouvre la sienne.
     */
    Component { id: ccHomeC;  HomelabBlock  { s: pill.s } }
    Component { id: ccSysC;   SystemBlock   { s: pill.s } }
    Component { id: ccXferC;  TransferBlock { s: pill.s } }
    Component { id: ccClipC;  ClipBlock     { s: pill.s } }
    Component { id: ccCalC; CcCalendarBlock { host: pill; clockSrc: clock } }

    /**
     * Tuile longue pour un réglage à curseur (luminosité/volume) : même carte
     * visuelle que [[QuickTile]] (badge rond, fond translucide, léger
     * agrandissement au survol) mais avec un curseur au lieu d'un titre/
     * sous-titre cliquable — pour que ces réglages, repliés sous "Plus de
     * réglages" avec les tuiles classiques, restent cohérents avec elles au
     * lieu de rester de simples lignes icône+curseur nues. HoverHandler
     * plutôt qu'une MouseArea plein cadre façon QuickTile : celle-ci
     * intercepterait le drag du HFader en dessous.
     */
    /** Volume d'une appli qui joue du son (AudioApps), sous le curseur de
     *  volume de la carte wifi : icône (clic = couper/rétablir), nom et
     *  curseur. Plus discrète que [[LongSliderTile]] : c'est un détail du
     *  volume général, pas un réglage à part. */
    /** Copie du curseur de luminosité, posée exactement sur l'original pendant
     *  qu'on le fait glisser (la carte, elle, s'efface) : non interactive, elle
     *  suit Backlight.brightness. */
    LongSliderTile { host: pill
        id: brightGhost
        property point at: Qt.point(0, 0)
        x: at.x
        y: at.y
        z: 50
        width: pill.ccBrightDrag && pill.ccBrightItem ? pill.ccBrightItem.width : wifiCard.brightnessSliderTileRef.width
        fixedH: pill.ccBrightDrag && pill.ccBrightItem ? pill.ccBrightItem.height : 0
        vertical: pill.ccBrightDrag && pill.ccBrightItem ? pill.ccBrightItem.vertical : false
        // Même habillage que le curseur qu'il remplace (sinon le style change en plein glisser).
        pillStyle: pill.ccBrightItem ? pill.ccBrightItem.pillStyle : false
        chevron: pill.ccBrightItem ? pill.ccBrightItem.chevron : false
        instant: true
        enabled: false
        glyph: "sun"
        title: pill.ccBrightItem ? pill.ccBrightItem.title : "Écran"
        value: (pill.ccBrightDrag && pill.ccBrightItem) ? pill.ccBrightItem.clamped : Backlight.brightness
        visible: opacity > 0.01
        opacity: (wifiCard.brightnessSliderTileRef.dragging || pill.ccBrightDrag) ? 1 : 0
        Behavior on opacity { NumberAnimation { duration: Motion.fast } }
    }
    Connections {
        target: wifiCard.brightnessSliderTileRef
        function onDraggingChanged() {
            if (wifiCard.brightnessSliderTileRef.dragging)
                brightGhost.at = wifiCard.brightnessSliderTileRef.mapToItem(pill, 0, 0);
        }
    }
    Connections {
        target: pill
        function onCcBrightDragChanged() {
            if (pill.ccBrightDrag && pill.ccBrightItem)
                brightGhost.at = pill.ccBrightItem.mapToItem(pill, 0, 0);
        }
    }

    /**
     * Survoler [[wifiBubble]] révèle cette petite carte détachée flottant en
     * dessous : un coup d'œil rapide au réseau wifi et à l'appareil bluetooth
     * sans ouvrir [[WifiSurface]]/[[BtSurface]] en entier. Même minuterie de
     * persistance pour que traverser l'écart entre bulle et carte ne la fasse
     * jamais clignoter fermée.
     */
    readonly property bool wifiHoverActive: wifiBubble.areaHovered || wifiCard.wifiCardHoverRef.hovered || ccSideHover.hovered
    property bool wifiCardOpen: false
    /** Poussé depuis shell.qml (Mod+Alt+N -> IPC wifiCard) : garde la carte
     *  ouverte indépendamment du survol, pour l'ouvrir/fermer au clavier sans
     *  passer la souris sur la bulle. */
    property bool wifiCardForced: false
    /**
     * Sous-vue affichée DANS la carte wifi à la place de son contenu habituel :
     * "" (carte normale), "wifi" (liste des réseaux), "bt" (appareils),
     * "sysmon", "battery" ou "power". Les surfaces correspondantes s'ouvraient
     * avant en faisant morpher le pill au centre de l'écran ; elles vivent
     * maintenant ici, à droite, dans la carte — et la carte reste ouverte tant
     * qu'une sous-vue est active (voir wifiCardHeld), retour par la flèche,
     * Échap ou un clic à l'extérieur.
     */
    property string wifiCardView: ""
    /** Centre de la tuile d'où sort le panneau (repère de la carte) ; x < 0 = ouverture sans effet de sortie. */
    property point expandOrigin: Qt.point(-1, -1)
    function expandFrom(item, view) {
        expandOrigin = item.mapToItem(wifiCard, item.width / 2, item.height / 2);
        setWifiCardView(view);
    }
    /** Un curseur de volume par appli (AppVolumeRow) en plein glisser. */
    property bool appVolDragging: false
    // brightnessSliderTile/volumeSliderTile.dragging (HFader.dragging) :
    // sans ça, glisser un des deux sliders pouvait fermer la carte en plein
    // geste — un MouseArea en grab exclusif (preventStealing, voir HFader)
    // peut faire louper des évènements de survol au HoverHandler de la
    // carte pendant le drag, le minuteur d'auto-fermeture se déclenchait
    // alors avant le relâchement de la souris (constaté en conditions
    // réelles : la carte disparaissait pendant le glisser, revenait au
    // relâchement).
    readonly property bool wifiCardHeld: wifiCardForced || wifiCardView !== ""
    /** Pages « de travail » épinglées : pas de voile qui capte les clics ni de
     *  clavier exclusif, pour pouvoir utiliser une autre fenêtre à côté (ex.
     *  glisser des vidéos depuis Thunar dans Fusion vidéo). Elles ne se
     *  ferment qu'avec leur flèche retour ou Échap. */
    readonly property bool wifiCardPinned: wifiCard.brightnessSliderTileRef.dragging || wifiCard.volumeSliderTileRef.dragging || appVolDragging || pill.ccDragging
    /** Poussé depuis shell.qml (IPC wifiCardView) : lu seulement, jamais
     *  écrit ici — c'est une liaison, l'écraser la casserait pour de bon. */
    property string wifiCardViewReq: ""
    onWifiCardViewReqChanged: setWifiCardView(wifiCardViewReq)
    /** Surfaces qui vivent dans la carte plutôt qu'au centre : les cinq
     *  vues d'état et toute la famille des réglages (index + sous-pages).
     *  Le reste (lanceur, presse-papier, fonds d'écran...) garde le centre. */
    readonly property var cardViews: ({
        wifi: 1, bt: 1, sysmon: 1, battery: 1, power: 1, wifiinfo: 1, hyprsunset: 1, dnd: 1,
        update: 1,
        nettest: 1, homepage: 1
    })
    readonly property bool subSettingsLike: wifiCardView !== "" && wifiCardView !== "wifi" && wifiCardView !== "bt"
        && wifiCardView !== "sysmon" && wifiCardView !== "battery" && wifiCardView !== "power"
        && wifiCardView !== "wifiinfo" && wifiCardView !== "hyprsunset" && wifiCardView !== "dnd"
    /** Seul chemin pour changer de sous-vue : la surface en place est
     *  d'abord fermée (open = false → son onActiveChanged de sortie tourne :
     *  arrêt du scan wifi, sondes Sysmon...) avant que le Loader ne la
     *  détruise, sinon ces effets de bord survivraient à la vue. */
    function setWifiCardView(view) {
        if (view === wifiCardView)
            return;
        if (view === "")
            expandOrigin = Qt.point(-1, -1);
        if (wifiCard.subLoaderRef.item)
            wifiCard.subLoaderRef.item.open = false;
        wifiCardView = view;
    }
    /** Navigation demandée par une surface hébergée dans la carte : reste
     *  dans la carte si la cible y vit, sinon ferme la sous-vue et ouvre la
     *  surface au centre comme avant. */
    function subNavigate(name) {
        if (cardViews[name] === 1)
            setWifiCardView(name);
        else {
            setWifiCardView("");
            requestSurface(name);
        }
    }
    /** Retour : une sous-page de réglages remonte à son index
     *  (backSurface), tout le reste revient à la carte normale. */
    function subViewBack() {
        var it = wifiCard.subLoaderRef.item;
        var back = (it && typeof it.backSurface === "string") ? it.backSurface : "";
        setWifiCardView(back);
    }
    /** Exposé pour que le gestionnaire de hover de shell.qml (à l'échelle de
     *  la fenêtre) puisse exclure ces deux zones du "survol du pill" — elles
     *  sont hors du corps du pill lui-même mais restent dans le masque
     *  d'entrée étendu. */
    property alias wifiBubbleItem: wifiBubble
    property alias wifiCardItem: wifiCard
    property alias wifiSideItem: ccSideCard
    property alias mediaBubbleItem: mediaBubble
    property alias recBubbleItem: recBubble
    property alias mediaCardItem: mediaCard
    property alias jellyBubbleItem: jellyInfoBubble
    property alias jellyInfoItem: jellyInfoBubble
    property alias jellyCardItem: jellyCard
    /** Dynamic V2 : le centre de contrôle vient d'être fermé par un clic sur l'heure. Sa carte reste « survolée » (l'heure est dedans) et le
     *  rouvrirait aussitôt : on retient la réouverture par survol jusqu'à ce que la souris l'ait quittée. */
    property bool ccDismissed: false
    function dismissCc() {
        ccDismissed = true;
        wifiCardCloseTimer.stop();
        wifiCardOpen = false;
    }
    onWifiHoverActiveChanged: {
        if (wifiHoverActive) {
            if (ccDismissed) return;
            wifiCardCloseTimer.stop();
            if (wifiBubble.areaHovered && !wifiCardOpen) wifiOpenDelay.restart();
            else wifiCardOpen = true;
        } else {
            wifiOpenDelay.stop();
            ccDismissed = false;
            if (!wifiCardHeld) wifiCardCloseTimer.restart();
        }
    }
    onWifiCardHeldChanged: {
        if (wifiCardHeld) {
            wifiCardCloseTimer.stop();
            wifiCardOpen = true;
        } else if (!wifiHoverActive) {
            wifiCardCloseTimer.restart();
        }
    }
    onWifiCardOpenChanged: if (!wifiCardOpen) setWifiCardView("")
    Timer { id: wifiOpenDelay; interval: 700; onTriggered: if (pill.wifiHoverActive && !pill.ccDismissed) pill.wifiCardOpen = true }
    Timer {
        id: wifiCardCloseTimer
        interval: 220
        onTriggered: if (!pill.wifiCardHeld) pill.wifiCardOpen = false
    }

    // ── Panneau latéral du centre de contrôle : les notifications dans une 2e carte collée à la première ──
    // (Réglages › Centre de contrôle › Panneau latéral). À gauche si la place le permet, sinon à droite.
    readonly property string ccSidePref: (ccOn && wifiCardView === "") ? CcLayout.liveSide : ""
    readonly property real ccSideGap: 8 * s
    readonly property bool ccSideLeft: ccSidePref === "left" && (pill.x + wifiCard.x - ccSideGap - 320 * s) >= 8 * s
    readonly property bool ccSideOn: ccSidePref !== ""
    /** Étendue du panneau latéral pour le masque d'entrée (voir inputPadRight / inputPadLeft). */
    readonly property real ccSidePadRight: (ccSideOn && !ccSideLeft && ccSideCard.visible) ? Math.max(0, ccSideCard.x + ccSideCard.width - width) : 0
    readonly property real ccSidePadLeft: (ccSideOn && ccSideLeft && ccSideCard.visible) ? Math.max(0, -ccSideCard.x) : 0

    RectangularShadow {
        x: ccSideCard.x
        y: ccSideCard.y
        width: ccSideCard.width
        height: ccSideCard.height
        radius: ccSideCard.radius
        visible: ccSideCard.visible
        opacity: ccSideCard.opacity
        scale: ccSideCard.scale
        transformOrigin: ccSideCard.transformOrigin
        readonly property real side: Ui.lightSide(pill.x + ccSideCard.x + ccSideCard.width / 2, pill.screenW)
        offset: Qt.vector2d(Ui.liquid ? -3 * side * pill.s : 0, (Ui.liquid ? 9 : 6) * pill.s)
        blur: (Ui.liquid ? 30 : 22) * pill.s
        color: Qt.rgba(0, 0, 0, Theme.shadowOpacity * (Ui.liquid ? 0.8 : 1))
    }
    Rectangle {
        id: ccSideCard
        width: 320 * pill.s
        height: Math.max(wifiCard.height, 260 * pill.s)
        radius: wifiCard.radius
        x: pill.ccSideLeft ? Math.round(wifiCard.x - pill.ccSideGap - width) : Math.round(wifiCard.x + wifiCard.width + pill.ccSideGap)
        y: wifiCard.y
        opacity: pill.ccSideOn ? wifiCard.opacity : 0
        visible: opacity > 0.01
        scale: wifiCard.scale
        transformOrigin: pill.ccSideLeft ? Item.TopRight : Item.TopLeft
        border.width: 1.5
        border.color: Ui.liquid ? "transparent" : Ui.edge
        GlassRim {}
        gradient: Gradient {
            GradientStop { position: 0.0; color: Ui.liquid ? Ui.cardGlassTop : Qt.alpha(Theme.cardTop, Ui.material ? 1 : Ui.fillAlpha) }
            GradientStop { position: 1.0; color: Ui.liquid ? Ui.cardGlassBot : (Ui.flat ? Qt.alpha(Theme.cardTop, Ui.material ? 1 : Ui.fillAlpha) : Qt.alpha(Theme.cardBot, Ui.material ? 1 : Ui.fillAlpha)) }
        }
        Rectangle {
            id: sideTint
            visible: !Theme.deep
            anchors.fill: parent
            radius: parent.radius
            readonly property color tone: Qt.hsla(Theme.vermLit.hslHue, Math.min(0.55, Math.max(0.3, Theme.vermLit.hslSaturation * 0.8)), 0.5, 0.12)
            gradient: Gradient {
                GradientStop { position: 0.0; color: sideTint.tone }
                GradientStop { position: 0.55; color: Qt.rgba(sideTint.tone.r, sideTint.tone.g, sideTint.tone.b, 0.05) }
                GradientStop { position: 1.0; color: Qt.rgba(sideTint.tone.r, sideTint.tone.g, sideTint.tone.b, 0.02) }
            }
        }
        HoverHandler { id: ccSideHover }
        Binding { target: pill; property: "ccNotifMaxPx"; value: ccSideCard.height - 24 * pill.s; when: pill.ccSideOn }
        Loader {
            anchors.fill: parent
            anchors.margins: 12 * pill.s
            active: pill.ccSideOn
            sourceComponent: pill.ccComp("notif")
        }
    }

    /** Ombre de [[wifiCard]], dessinée À PART derrière elle : avant, la carte
     *  entière passait par un calque MultiEffect pour porter son ombre, ce
     *  qui redessinait tout son contenu depuis une texture décalée — texte
     *  des Réglages et de leurs pages flou / pixelisé en permanence. Même
     *  géométrie, même apparition (fondu + zoom depuis le coin haut-gauche). */
    RectangularShadow {
        x: wifiCard.x
        y: wifiCard.y
        width: wifiCard.width
        height: wifiCard.height
        radius: wifiCard.radius
        visible: wifiCard.visible && !pill.v2
        opacity: wifiCard.opacity
        scale: wifiCard.scale
        transformOrigin: Item.TopLeft
        // Verre liquide : même ombre que CardFrame (portée plus haute et plus large, décalée selon la place sur l'écran) + ombre de contact.
        readonly property real side: Ui.lightSide(pill.x + wifiCard.x + wifiCard.width / 2, pill.screenW)
        offset: Qt.vector2d(Ui.liquid ? -3 * side * pill.s : 0, (Ui.liquid ? 9 : 6) * pill.s)
        blur: (Ui.liquid ? 30 : 22) * pill.s
        color: Qt.rgba(0, 0, 0, Theme.shadowOpacity * (Ui.liquid ? 0.8 : 1))
    }
    RectangularShadow {
        x: wifiCard.x
        y: wifiCard.y
        width: wifiCard.width
        height: wifiCard.height
        radius: wifiCard.radius
        visible: wifiCard.visible && Ui.liquid && !pill.v2
        opacity: wifiCard.opacity
        scale: wifiCard.scale
        transformOrigin: Item.TopLeft
        readonly property real side: Ui.lightSide(pill.x + wifiCard.x + wifiCard.width / 2, pill.screenW)
        offset: Qt.vector2d(-1 * side * pill.s, 2 * pill.s)
        blur: 8 * pill.s
        color: Qt.rgba(0, 0, 0, Theme.shadowOpacity * 0.55)
    }

    // Centre de contrôle : voir components/ControlCenterCard.qml.
    ControlCenterCard { id: wifiCard; host: pill }

    // Barre avec débit soudé : une seule ombre douce sous l'encoche et le débit.
    RectangularShadow {
        visible: pill.netAttached
        y: -20 * pill.s
        width: pill.width + (pill.netAttached ? pill.netSpeedItem.width - 1 : 0)
        height: pill.height + 20 * pill.s
        radius: 19 * pill.s
        offset: Qt.vector2d(0, 3 * pill.s)
        blur: 16 * pill.s
        color: Qt.rgba(0, 0, 0, Theme.shadowOpacity)
    }

    /** Capsule OSD affichée. Hors Barre et au repos, seuls le corps et l'heure s'effacent : les bulles fondent au lieu de clignoter. */
    property bool osdShown: false
    readonly property bool osdSoft: !stripBar && mode === "rest"
    readonly property bool osdOverBody: osdShown && osdSoft
    property real osdFade: osdOverBody ? 0 : 1
    Behavior on osdFade { NumberAnimation { duration: Motion.ms(140) } }
    IslandBody { id: body; host: pill; visible: !pill.osdOverBody }
    // Clic du milieu sur l'île au repos ou au survol : lecture / pause du lecteur actif (24/12/2026). N'accepte que ce
    // bouton : les clics gauche et droit passent aux éléments en dessous.
    MouseArea {
        anchors.fill: body
        acceptedButtons: Qt.MiddleButton
        enabled: (pill.mode === "rest" || pill.mode === "hover") && (pill.hasMedia || JellyNow.active)
        onClicked: {
            if (pill.jellyOnly) { JellyNow.toggle(); return; }
            var a = Players.active;
            if (a && a.canTogglePlaying) a.togglePlaying();
        }
    }

    // Barre : les deux raccords évasés de l'encoche, de la même couleur que le corps.
    Repeater {
        model: [false, true]
        delegate: NotchEar {
            required property bool modelData
            rightSide: modelData
            r: 11 * pill.s
            x: modelData ? pill.width + (pill.netAttached ? pill.netSpeedItem.width - 1 : 0) : -r
            y: 0
            fill: Ui.liquid ? Ui.glassTop : Qt.alpha(Theme.cardTop, Ui.material ? 1 : Ui.fillAlpha)
            opacity: body.topFlat
            visible: opacity > 0.01
        }
    }

    // Barre : liseré d'alerte autour de l'encoche (batterie faible, VPN).
    Loader {
        active: pill.stripBar
        z: 5
        sourceComponent: NotchEdge {
            s: pill.s
            bodyW: pill.width + (pill.netAttached ? pill.netSpeedItem.width - 1 : 0)
            bodyH: pill.height
            visible: pill.mode === "rest" && opacity > 0.01
        }
    }

    /** La miniature d'une capture est en train de rentrer : l'heure attend qu'elle soit passée. */
    property bool swallowing: false
    ShotSwallow { host: pill }

    // ── Effets de l'île liés aux notifications ─────────────────────────────
    readonly property bool fxFace: mode === "rest" || mode === "hover" || mode === "toast"

    /** 4. Verre : reflet clair en haut de l'île, qui s'efface vers le bas. */
    Rectangle {
        anchors.fill: body
        radius: pill.morphRadius
        visible: pill.fxFace && !pill.stripBar
        gradient: Gradient {
            GradientStop { position: 0.0; color: Ui.flat ? Qt.rgba(1, 1, 1, 0.0) : Qt.rgba(1, 1, 1, 0.07) }
            GradientStop { position: 0.45; color: Qt.rgba(1, 1, 1, 0.0) }
        }
    }

    /**
     * Rest anchor for Ame: the 時 kanji centre. The idle outline condenses into
     * the bead here before it moves.
     */
    readonly property point wakePoint: {
        void pill.width;
        void pill.height;
        return rest.restKanjiItem.mapToItem(pill, rest.restKanjiItem.width / 2, rest.restKanjiItem.height / 2);
    }

    /**
     * Bead target while hovered. soulTarget is a sticky key written by the hover
     * sources: the bead parks on the last focused dot or icon and glides to the
     * next, so crossing a gap between targets doesn't snap it back to the active
     * workspace. Pill geometry is voided so the anchor follows the hover morph,
     * the point stays live.
     */
    readonly property point soulPoint: {
        void pill.width;
        void pill.height;
        const drop = 12 * pill.s;
        // Dynamic V2 : la rangée d'espaces du survol classique est cachée (sa position tombait sur la date) ;
        // la perle se pose sous les espaces de la carte de survol V2 (DynamicHover).
        const w = pill.v2 ? hover.dynHoverItem.wsRef : hover.wsItem;
        if (!pill.v2 && soulTarget === "ws" && soulWsIndex >= 0) {
            void hover.wsItem.activeName;
            void hover.wsItem.width;
            const p = hover.wsItem.mapToItem(pill, hover.wsItem.slotCenterX(soulWsIndex), hover.wsItem.height / 2);
            return Qt.point(p.x, p.y + drop);
        }
        void w.width;
        return w.mapToItem(pill, w.activeDotPoint.x, w.activeDotPoint.y + drop);
    }

    /**
     * Which open surface owns Ame's anchor. Each surface exports its own
     * `ameForm`/`amePoint`; the pill picks the open surface's `ame` from the
     * descriptor and maps it. Null = nothing open (or a surface with no anchor,
     * e.g. wallpaper), so Ame falls back to the pill's own hover/wake anchor.
     */
    readonly property var ameSurface: (surfaceOpen && surfaces[surface] !== undefined)
        ? surfaces[surface].ame() : null

    Ame {
        id: ame
        anchors.fill: parent
        s: pill.s
        heat: (pill.powerOpen && ldPower.item) ? ldPower.item.holdProgress : 0
        wake: pill.wakePoint
        wickDir: pill.powerOpen ? 1 : -1
        form: pill.ameSurface ? pill.ameSurface.ameForm
            : (pill.mode === "hover" && pill.hoverSoulGate && !pill.v2 ? "soul" : "off")
        point: pill.ameSurface
            ? Qt.point(pill.ameSurface.x + pill.ameSurface.amePoint.x,
                       pill.ameSurface.y + pill.ameSurface.amePoint.y)
            : (pill.mode === "hover" ? pill.soulPoint : pill.wakePoint)
    }

    /**
     * Largeur d'entrée supplémentaire au-delà du bord droit du pill tant que
     * la bulle wifi dépasse là, pour que le masque de fenêtre couvre sa
     * moitié externe. pill.hovered est alimenté par un HoverHandler à
     * l'échelle de la fenêtre dans shell.qml : les évènements pointeur
     * n'existent que dans le masque d'entrée, donc "fenêtre survolée" veut
     * dire "pointeur sur le pill (ou la bulle)". Ça évite le clignotement de
     * hover par élément et le morph de largeur centré que les MouseArea
     * enfants provoqueraient sinon.
     */
    /**
     * batteryAlert est centrée sur le pill et souvent plus large que lui : la
     * moitié qui dépasse de chaque côté a besoin de la même extension de
     * masque que la bulle wifi, sinon son bouton OK ne reçoit jamais le clic.
     */
    /** wifiCard s'étend vers la droite depuis la bulle wifi, mediaCard vers
     *  la gauche depuis la bulle média (voir leurs ancrages plus haut) : sans
     *  ces termes, le masque d'entrée s'arrêtait au bord de chaque bulle et
     *  l'essentiel de la carte ouverte ne recevait plus les clics. */
    readonly property real wifiCardPad: (wifiCardOpen && wifiBubble.shown) ? Math.max(ccSidePadRight, Math.max(0, wifiCard.x + wifiCard.width - width)) : 0
    readonly property real mediaCardPad: (mediaCardOpen && mediaBubble.shown) ? Math.max(0, -mediaCard.x) : 0
    /** Carte détail du transfert Jellyfin : même raison que mediaCardPad,
     *  -jellyCard.x capte sa pleine extension à gauche quelle que soit la
     *  position de jellyBubble (à côté du pill ou plus loin si mediaBubble
     *  occupe déjà la place la plus proche). */
    readonly property real jellyCardPad: jellyCardVisible ? Math.max(0, -jellyCard.x) : 0
    readonly property real inputPadRight: Math.max(wifiBubble.shown ? wifiBubble.width + bubGap : 0, wifiCardPad,
        jellyBubble.shown ? jellyInfoBubble.x + jellyInfoBubble.width - width + 6 * s : 0,
        jellyCardVisible ? jellyCard.x + jellyCard.width - width + 6 * s : 0,
        rEndUpd > width + 20 * s ? rEndUpd - width + 6 * s : 0)
    /** mediaBubble et jellyBubble peuvent toutes deux être visibles en même
     *  temps (écoute/visionnage + envoi en cours) à des positions
     *  différentes (voir jellyBubble.x) : -x capte directement l'extension
     *  réelle de chacune plutôt qu'un calcul à plat qui suppose une bulle
     *  seule contre le bord du pill. */
    readonly property real inputPadLeft: Math.max(
        mediaBubble.shown ? -mediaBubble.x : 0,
        jellyBubble.shown ? -jellyBubble.x : 0,
        watchBubble.shown ? -watchBubble.x : 0,
        flowLEnd < 0 ? -flowLEnd + 6 * s : 0,
        mediaCardPad, jellyCardPad, (wifiCardOpen && wifiBubble.shown) ? ccSidePadLeft : 0)
    /**
     * Hauteur d'entrée supplémentaire sous le pill tant qu'une carte de hover
     * (wifi, média ou transfert Jellyfin) est ouverte, pour que le masque de
     * fenêtre descende assez bas et continue de recevoir les évènements
     * hover/clic dessus.
     */
    readonly property real inputPadBottom: Math.max(
        (wifiCardOpen && wifiBubble.shown) ? 10 * s + Math.max(wifiCard.height, ccSideOn ? ccSideCard.height : 0) : 0,
        (mediaCardOpen && mediaBubble.shown) ? 10 * s + mediaCard.height : 0,
        jellyCardVisible ? 10 * s + jellyCard.height : 0,
        dlBubble.shown ? dlBubble.y + dlBubble.height - height : 0,
        copyBubble.shown ? copyBubble.y + copyBubble.height - height : 0,
        watchBubble.shown ? watchBubble.y + watchBubble.height - height : 0,
        flowHasRow2 ? restH / 2 + 13 * s + 34 * s - height + 6 * s : 0,
        stacked && stackOpen && stackIds.length > 0 ? restH / 2 - 13 * s + stackDys[stackIds[stackIds.length - 1]] + flowItem(stackIds[stackIds.length - 1]).height - height + 8 * s : 0)

    onHoveredChanged: {
        if (hovered) {
            if (pill.stripBar && Flags.stripHoverMedia && Flags.expandTo === "media" && pill.hasMedia && !pill.pinned
                && !pill.surfaceOpen && !pill.dragActive && !quickChoosing && !quickCounting
                && bootSettled && !toastActive) {
                /* Bande + lecture en cours : le survol ouvre la carte lecture (pochette, titre,
                 * progression, commandes, débit, casque), comme chez ukishima. */
                pill.requestSurface("media");
            } else if (Flags.autoHide && !revealSession && !expanded && !surfaceOpen
                && !quickChoosing && !quickCounting) {
                hoverEngageTimer.action = "reveal";
                hoverEngageTimer.restart();
                revealTimer.stop();
            } else if (bootSettled && !revealSession && !toastActive) {
                /* A toast owns the pill; hovering it must not latch an expansion
                 * underneath, or the pill stays open once the toast is dismissed. */
                hoverEngageTimer.action = "latch";
                hoverEngageTimer.restart();
                graceTimer.stop();
            }
        } else {
            hoverEngageTimer.stop();
            if (!pinned && !surfaceOpen && !revealSession)
                hoverLatch = false;
            graceTimer.restart();
            revealTimer.start();
        }
    }

    /**
     * Absorbe un éventuel frame parasite où pill.hovered bascule à vrai juste
     * au moment où le pointeur entre sur la bulle/carte wifi : shell.qml
     * exclut désormais cette zone par un vrai calcul de rectangle (voir
     * overWifiZone), mais un délai de filet de sécurité reste utile en cas de
     * léger décalage entre la mise à jour du pointeur et celle de la
     * géométrie. N'engager le hover-latch qu'après ce court délai — et
     * seulement si toujours survolé à ce moment — permet à un faux positif
     * d'un seul frame de se corriger avant de devenir visible, plutôt que de
     * faire gonfler le pill un instant à chaque approche de la bulle.
     */
    Timer {
        id: hoverEngageTimer
        interval: 70
        property string action: ""
        onTriggered: {
            if (!pill.hovered)
                return;
            if (action === "reveal")
                pill.revealSession = true;
            else if (action === "latch")
                pill.hoverLatch = true;
        }
    }

    Timer {
        id: graceTimer
        interval: 300
        onTriggered: {
            if (pill.morphCloseness < 0.95) {
                graceTimer.restart();
                return;
            }
            pill.hoverLatch = false;
        }
    }

    /**
     * Ends a reveal session once the pointer has left the reveal strip and the
     * collapsed pill (and nothing else holds the pill open). The interval is a
     * grace window so the strip -> pill handoff never drops the session mid-move.
     */
    Timer {
        id: revealTimer
        interval: 350
        onTriggered: {
            if (!pill.hovered && !pill.pinned && !pill.surfaceOpen)
                pill.revealSession = false;
        }
    }

    TapHandler {
        enabled: !pill.surfaceOpen
        gesturePolicy: TapHandler.WithinBounds
        onTapped: (ep) => {
            /* Barre fine : seul le clic sur le logo / la pochette du média ouvre la carte lecture. Un clic sur l'heure (ou ailleurs
             * sur la barre) la déploie comme quand rien ne joue. */
            const art = pill.stripBar && rest.stripArtItem.visible ? pill.mapToItem(rest.stripArtItem, ep.position.x, ep.position.y) : null;
            const onArt = art !== null && art.x >= -6 * pill.s && art.x <= rest.stripArtItem.width + 6 * pill.s
                && art.y >= -6 * pill.s && art.y <= rest.stripArtItem.height + 6 * pill.s;
            if (onArt && Flags.expandTo === "media" && (pill.hasMedia || pill.jellyOnly) && !pill.dragActive && !pill.pinned) {
                /* Barre fine + lecture en cours : le clic sur le média ouvre la carte lecture. Après les autres clics (wifi, tray…) :
                 * s'ils ont ouvert une carte, on n'y touche pas. */
                Qt.callLater(function () { if (!pill.surfaceOpen) pill.requestSurface("media"); });
            } else if (Flags.autoHide) {
                pill.hoverLatch = !pill.hoverLatch;
            } else {
                pill.pinned = !pill.pinned;
            }
        }
    }

    // Molette sur l'île au repos ou au survol : volume ; avec Maj, clic droit maintenu ou défilement horizontal : espace de travail.
    WheelHandler {
        enabled: pill.mode === "rest" || pill.mode === "hover"
        acceptedDevices: PointerDevice.Mouse | PointerDevice.TouchPad
        /** Le pavé tactile envoie de petits pas : on attend l'équivalent d'un cran de molette (120). */
        property real acc: 0
        property bool accSpaces: false
        onWheel: (ev) => {
            const sideways = Math.abs(ev.angleDelta.x) > Math.abs(ev.angleDelta.y);
            const spaces = sideways || (ev.modifiers & Qt.ShiftModifier) !== 0 || (ev.buttons & Qt.RightButton) !== 0;
            if (spaces !== accSpaces) { acc = 0; accSpaces = spaces; }
            acc += sideways ? ev.angleDelta.x : ev.angleDelta.y;
            if (Math.abs(acc) < 120) return;
            const up = acc > 0;
            acc = 0;
            if (spaces) Hyprland.dispatch('hl.dsp.focus({ workspace = "' + (up ? "e-1" : "e+1") + '" })');
            else Quickshell.execDetached(["wpctl", "set-volume", "-l", "1.0", "@DEFAULT_AUDIO_SINK@", up ? "5%+" : "5%-"]);
        }
    }

    property var installQueue: []

    /** Replie filtre de nuit/veille sous "Plus de réglages" dans la carte
     *  wifi, pour garder la carte courte (voir moreSettingsCol). */
    property bool moreSettingsOpen: false

    /** Fichiers video deposes sur l'ile en attente du choix de dossier
     *  (voir [[jellyChooser]]) : X / Films / Series, memes categories que
     *  jellysync-watch.py. Une simple copie dans le bon sous-dossier de
     *  vers-jelly suffit, le watcher se charge du reste (envoi + suppression
     *  une fois transfere). */
    property var jellyDropFiles: []
    property bool jellyChooserOpen: false
    /** Poussé depuis shell.qml (IPC jellyOffer, dépôt sur le widget Homepage) : ouvre le choix du dossier Jellyfin. */
    property var jellyOffer: []
    onJellyOfferChanged: if (jellyOffer.length > 0) { pill.jellyDropFiles = jellyOffer; pill.jellyChooserOpen = true; }

    function sendJellyFiles(category) {
        /** jelly-send.sh copie vers vers-jelly et mémorise l'origine des
         *  fichiers de « South Park » pour les supprimer une fois envoyés. */
        Quickshell.execDetached(["bash", Quickshell.env("HOME") + "/.config/Scripts/jellyfin/jelly-send.sh", category].concat(pill.jellyDropFiles));
        pill.jellyChooserOpen = false;
        pill.jellyDropFiles = [];
    }

    function localPath(url) {
        var s = String(url);
        if (s.indexOf("file://") === 0)
            s = s.substring(7);
        return decodeURIComponent(s);
    }

    readonly property var dropExt: /\.(appimage|deb|rpm|flatpakref|flatpak|zip|tgz|txz|tbz2|ttf|otf|png|jpe?g|webp)$|\.(pkg\.)?tar\.(gz|xz|bz2|zst)$/i
    /** Memes extensions video que jellysync-watch.py (EXT_OK), moins .ts qui
     *  a son propre chemin (voir tsDropExt) : un fichier qui ne matche ni
     *  dropExt, ni ceci, ni tsDropExt reste "bad", pas de faux-positif
     *  Jellyfin. */
    readonly property var videoDropExt: /\.(mp4|mkv|avi|mov|m4v|wmv|mpg|mpeg)$/i
    /** .ts depose sur l'ile : conversion MP4 directe (voir dropDropped),
     *  plutot que le choix de dossier Jellyfin des autres videos. */
    readonly property var tsDropExt: /\.ts$/i

    function droppablePaths(urls) {
        var out = [];
        for (var i = 0; i < urls.length; i++)
            if (pill.dropExt.test(String(urls[i])))
                out.push(pill.localPath(urls[i]));
        return out;
    }

    function droppableVideos(urls) {
        var out = [];
        for (var i = 0; i < urls.length; i++) {
            var s = String(urls[i]);
            if (pill.videoDropExt.test(s) || pill.looksLikeFolder(s))
                out.push(pill.localPath(urls[i]));
        }
        return out;
    }

    /** Heuristique dossier : un nom sans point dans son dernier segment de
     *  chemin. Pas de stat filesystem ici (dropEntered tourne au survol, pas
     *  question de bloquer sur un appel synchrone) — un fichier sans
     *  extension tomberait ici aussi, mais atterrirait juste, inerte, dans
     *  vers-jelly/ (jellysync-watch.py le filtre par EXT_OK), rien de cassé. */
    function looksLikeFolder(url) {
        var p = pill.localPath(url);
        var base = p.substring(p.lastIndexOf("/") + 1);
        return base.length > 0 && base.indexOf(".") === -1;
    }

    function droppableTs(urls) {
        var out = [];
        for (var i = 0; i < urls.length; i++)
            if (pill.tsDropExt.test(String(urls[i])))
                out.push(pill.localPath(urls[i]));
        return out;
    }

    /** Conversion .ts -> .mp4 (voir ts-to-mp4.sh) : un fichier .ts depose
     *  part direct en conversion, pas de choix de dossier a faire (une
     *  seule destination, tsconvert/, recreee au besoin par le script
     *  lui-meme). */
    function convertTsFiles(paths) {
        var cmd = ["bash", Quickshell.env("HOME") + "/.config/Scripts/quickshell/ts-to-mp4.sh"];
        for (var i = 0; i < paths.length; i++)
            cmd.push(paths[i]);
        Quickshell.execDetached(cmd);
    }

    function dropLabel(urls) {
        var p = pill.localPath(urls.length ? urls[0] : "");
        return p.substring(p.lastIndexOf("/") + 1).replace(pill.dropExt, "");
    }

    property bool installedAny: false
    property bool installedApp: false
    property bool installFailed: false
    property string installKind: "app"
    property string installAction: "new"
    property string installLine: ""
    property string installProto: ""
    property string installPct: ""
    property int installSeconds: 0

    function runNextInstall() {
        if (pill.installQueue.length === 0) {
            pill.dragStage = pill.installedAny ? "done" : "fail";
            (pill.installedAny ? dropDoneTimer : dropBadTimer).restart();
            return;
        }
        var next = pill.installQueue.shift();
        pill.dragName = next.substring(next.lastIndexOf("/") + 1).replace(pill.dropExt, "");
        pill.installLine = "";
        pill.installProto = "";
        pill.installPct = "";
        installProc.command = ["bash", Config.hyprPath("scripts", "app-install.sh"), "install", next];
        installProc.running = true;
    }

    /**
     * Streams installer stdout instead of collecting it: slow backends (flatpak
     * runtime pulls, pacman) narrate their steps, and the drop face mirrors the
     * newest line live. The machine-readable result is the one tab-separated
     * kind-prefixed line, fished out of the stream as it passes.
     */
    Process {
        id: installProc
        stdout: SplitParser {
            onRead: (data) => {
                var seg = data.split("\r").pop().replace(/\x1b\[[0-9;]*[a-zA-Z]/g, "").trim();
                if (seg.length === 0)
                    return;
                if (/^(app|native|font|wallpaper)\t/.test(seg)) {
                    pill.installProto = seg;
                } else {
                    pill.installLine = seg;
                    var pct = seg.match(/(\d{1,3})\s*%/);
                    if (pct && Number(pct[1]) <= 100)
                        pill.installPct = pct[1] + "%";
                }
            }
        }
        onExited: (exitCode) => {
            if (exitCode === 0 && pill.installProto.length > 0) {
                pill.installedAny = true;
                var parts = pill.installProto.split("\t");
                pill.installKind = parts[0];
                pill.installAction = parts[2];
                if (parts[0] === "app" || parts[0] === "native")
                    pill.installedApp = true;
                if (parts[0] === "font" && parts.length >= 4)
                    droppedFont.source = "file://" + parts[3];
            } else {
                pill.installFailed = true;
            }
            pill.runNextInstall();
        }
    }

    Timer {
        interval: 1000
        repeat: true
        running: pill.dragStage === "installing"
        onTriggered: pill.installSeconds++
    }

    /**
     * Registers a just-dropped font in this running process; the fontconfig
     * cache alone only reaches apps started later. Ready -> the font picker's
     * family list refreshes and the new face shows up without a restart.
     */
    FontLoader {
        id: droppedFont
        onStatusChanged: if (status === FontLoader.Ready) Theme.refreshFonts()
    }

    Timer {
        id: dropDoneTimer
        interval: 1100
        onTriggered: {
            pill.dragActive = false;
            pill.dragStage = "";
            if (pill.installedApp)
                pill.requestSurface("launcher");
        }
    }

    Timer {
        id: dropBadTimer
        interval: 1300
        onTriggered: {
            pill.dragActive = false;
            pill.dragStage = "";
        }
    }

    /**
     * Shared drop lifecycle. Entered during a drag (either over the pill itself
     * or over the auto-hide reveal strip in shell.qml), dropped at release.
     * Extracted so the hidden pill's reveal strip can hand drops straight into
     * the same install flow the resting pill uses.
     */
    function dropEntered(urls) {
        pill.dragActive = true;
        if (pill.droppablePaths(urls).length > 0)
            pill.dragStage = "hover";
        else if (pill.droppableTs(urls).length > 0)
            pill.dragStage = "tsconvert";
        else if (pill.droppableVideos(urls).length > 0)
            pill.dragStage = "jelly";
        else
            pill.dragStage = "bad";
        pill.dragName = pill.dropLabel(urls);
    }

    function dropExited() {
        if (pill.dragStage === "hover" || pill.dragStage === "bad" || pill.dragStage === "jelly" || pill.dragStage === "tsconvert") {
            pill.dragActive = false;
            pill.dragStage = "";
        }
    }

    function dropDropped(urls) {
        var files = pill.droppablePaths(urls);
        if (files.length === 0) {
            var tsFiles = pill.droppableTs(urls);
            if (tsFiles.length > 0) {
                pill.dragActive = false;
                pill.dragStage = "";
                pill.convertTsFiles(tsFiles);
                return;
            }
            var videos = pill.droppableVideos(urls);
            if (videos.length > 0) {
                pill.dragActive = false;
                pill.dragStage = "";
                pill.jellyDropFiles = videos;
                pill.jellyChooserOpen = true;
                return;
            }
            pill.dragActive = true;
            pill.dragStage = "bad";
            pill.dragName = pill.dropLabel(urls);
            dropBadTimer.restart();
            return;
        }
        pill.dragActive = true;
        pill.dragStage = "installing";
        pill.installedAny = false;
        pill.installedApp = false;
        pill.installFailed = false;
        pill.installKind = "app";
        pill.installAction = "new";
        pill.installSeconds = 0;
        pill.installQueue = files;
        pill.runNextInstall();
    }

    /**
     * File drops land only on the resting pill; an open surface turns the pill
     * into a fullscreen modal that swallows the drag before it can start.
     * app-install.sh routes each drop by type (apps install, fonts land in the
     * font dir, images become the wallpaper), anything else flashes a rejection.
     */
    DropArea {
        anchors.fill: parent
        enabled: !pill.surfaceOpen && pill.dragStage !== "installing" && pill.dragStage !== "done"
        keys: ["text/uri-list"]
        onEntered: (drag) => {
            drag.acceptProposedAction();
            pill.dropEntered(drag.urls);
        }
        onExited: pill.dropExited()
        onDropped: (drop) => {
            drop.acceptProposedAction();
            pill.dropDropped(drop.urls);
        }
    }

    /**
     * Drop-zone face: corner brackets frame a stage glyph and label that walk
     * from "drop to install" through the spinner to a checkmark. Shares the morph
     * fade of the other pill faces, so it grows in as the pill reaches its size.
     */
    DragOverView { id: dragOverView; pill: pill }

    RestFace { id: rest; host: pill; clockSrc: clock }

    /**
     * Dynamic V2 : l'heure est UN SEUL élément qui voyage — grosse en haut à gauche de la carte de survol, elle glisse et
     * rétrécit vers le coin haut-gauche du centre de contrôle (et revient au clic sur elle), au lieu de s'effacer pour
     * réapparaître ailleurs. Taille animée par `scale` (pas par pixelSize : entier, saccadé).
     */
    RollText {
        id: v2Clock
        z: 30
        readonly property bool inCc: pill.mode === "dcc" && pill.wifiCardView === ""
        readonly property real hoverScale: 0.78
        readonly property real ccScale: 0.4
        readonly property real k: inCc ? ccScale : hoverScale
        text: clock.hhmm
        color: Theme.cream
        font.family: Theme.font
        font.pixelSize: 40 * pill.s
        font.weight: Font.DemiBold
        font.features: { "tnum": 1 }
        transformOrigin: Item.TopLeft
        scale: k
        // Carte de survol : centrée au-dessus de la semaine (à droite) ; centre de contrôle : coin haut-gauche.
        x: inCc ? 18 * pill.s : pill.hoverW - 22 * pill.s - pill.hoverRightW / 2 - implicitWidth * hoverScale / 2
        y: inCc ? 12 * pill.s + (24 * pill.s - implicitHeight * ccScale) / 2 : 14 * pill.s
        opacity: pill.v2 && (pill.mode === "hover" || (inCc && pill.ccV2)) ? 1 : 0
        visible: opacity > 0.01
        Behavior on x { NumberAnimation { duration: Motion.morph; easing.type: Motion.easeMorph; easing.bezierCurve: Motion.morphCurve } }
        Behavior on y { NumberAnimation { duration: Motion.morph; easing.type: Motion.easeMorph; easing.bezierCurve: Motion.morphCurve } }
        Behavior on scale { NumberAnimation { duration: Motion.morph; easing.type: Motion.easeMorph; easing.bezierCurve: Motion.morphCurve } }
        Behavior on opacity { NumberAnimation { duration: Motion.fast } }
        /** Dans le centre de contrôle, un clic sur l'heure le referme (retour à la carte de survol). */
        MouseArea {
            anchors.fill: parent
            anchors.margins: -6 * pill.s
            enabled: v2Clock.inCc || pill.mode === "hover"
            cursorShape: Qt.PointingHandCursor
            onClicked: {
                // Carte de survol : un clic sur l'heure ouvre le calendrier, comme dans Bubble.
                if (!v2Clock.inCc) { pill.requestSurface("calendar"); return; }
                // Referme le centre de contrôle et revient à la carte de survol (heure, date, lecture, espaces).
                pill.dismissCc();
                IleBus.call("wifiCard", [pill.screenName]);
            }
        }
    }

    HoverFace { id: hover; host: pill; clockSrc: clock; v2ClockSrc: v2Clock }

    FlyArt { id: flyArt; host: pill }
    function flyCover(src, disc) { flyArt.go(src, disc); }

    /**
     * Morphing surfaces, one tail-unloaded Loader each (see surfaceItem). Eager,
     * they dominated startup and per-monitor RAM; now a surface is built
     * synchronously on its first open, kept for one private tiered countdown
     * after it stops being open, then dropped — so nothing is retained for surfaces
     * the user never opens, and closed ones don't linger past their own tail. Each
     * loader fills the pill so the PillSurface inside anchors exactly as it did as a
     * direct child.
     */

    /* Chaque surface est chargée par ADRESSE (setSource) et non par type : un `sourceComponent: Calendar {}` fait compiler
     * le fichier à chaque démarrage de l'île, même si la surface n'est jamais ouverte (Quickshell ne met pas le QML en cache). */
    SurfaceLoader { id: ldOverview; host: pill; file: "OverviewSurface"; isOpen: pill.overviewOpen }

    SurfaceLoader { id: ldCalendar; host: pill; file: "Calendar"; isOpen: pill.calendarOpen; closeSignal: false }

    SurfaceLoader { id: ldWeather; host: pill; file: "WeatherSurface"; isOpen: pill.weatherOpen }

    SurfaceLoader { id: ldNotif; host: pill; file: "NotifCenter"; isOpen: pill.notifOpen }

    SurfaceLoader { id: ldLauncher; host: pill; file: "Launcher"; isOpen: pill.launcherOpen }

    Loader {
        id: ldJellyHist
        active: false
        anchors.fill: parent
        Component.onCompleted: setSource(Qt.resolvedUrl("surfaces/JellyHistory.qml"), {
            s: Qt.binding(function () { return pill.s; }),
            tab: Qt.binding(function () { return pill.jellyHistTab; }),
            open: Qt.binding(function () { return pill.jellyHistOpen; }),
            morphCloseness: Qt.binding(function () { return pill.morphCloseness; })
        })
        onLoaded: {
            item.tabChanged.connect(function () {
                pill.jellyHistTab = item.tab;
            });
            item.requestClose.connect(function () {
                pill.requestClose();
            });
        }
    }

    SurfaceLoader { id: ldClip; host: pill; file: "Clipboard"; isOpen: pill.clipboardOpen }

    SurfaceLoader { id: ldWall; host: pill; file: "Wallpaper"; isOpen: pill.wallpaperOpen }

    SurfaceLoader { id: ldPower; host: pill; file: "Power"; isOpen: pill.powerOpen }

    SurfaceLoader { id: ldDisposition; host: pill; file: "DispositionSurface"; isOpen: pill.dispositionOpen }

    SurfaceLoader { id: ldWifi; host: pill; file: "WifiSurface"; isOpen: pill.wifiOpen; extra: ({ barWindow: function () { return pill.barWindow; } }) }

    SurfaceLoader { id: ldBt; host: pill; file: "BtSurface"; isOpen: pill.btOpen }

    SurfaceLoader { id: ldBattery; host: pill; file: "BatterySurface"; isOpen: pill.batteryOpen }

    SurfaceLoader { id: ldRecorder; host: pill; file: "Recorder"; isOpen: pill.recorderOpen; extra: ({ screenName: function () { return pill.screenName; } }) }

    Loader {
        id: ldMedia
        active: false
        anchors.fill: parent
        Component.onCompleted: setSource(Qt.resolvedUrl("surfaces/MediaSurface.qml"), {
            s: Qt.binding(function () { return pill.s; }),
            open: Qt.binding(function () { return pill.mediaSurfOpen; }),
            morphCloseness: Qt.binding(function () { return pill.morphCloseness; }),
            topFlat: Qt.binding(function () { return pill.stripBar ? 1 : 0; }),
            pinned: Qt.binding(function () { return pill.pinned; })
        })
        onLoaded: {
            item.requestClose.connect(function () {
                pill.requestClose();
            });
            item.requestPin.connect(function () {
                pill.forcePinned = !pill.forcePinned;
            });
            item.requestExpand.connect(function () {
                // « Étendre » : l'île reste ouverte sur la barre (espaces, heure, wifi, Bluetooth,
                // batterie…) même quand le curseur la quitte ; un clic sur l'île la referme.
                pill.requestClose();
                pill.hoverLatch = true;
                pill.pinned = true;
            });
        }
    }

    SurfaceLoader { id: ldSysmon; host: pill; file: "SysmonSurface"; isOpen: pill.sysmonOpen }





    SurfaceLoader { id: ldUpdate; host: pill; file: "UpdateSurface"; isOpen: pill.updateOpen; settings: true; surfaceSignal: true }


    SurfaceLoader { id: ldApercu; host: pill; file: "ApercuSurface"; isOpen: pill.apercuOpen; settings: true; surfaceSignal: true }

    SurfaceLoader { id: ldAlertes; host: pill; file: "AlertesSurface"; isOpen: pill.alertesOpen; settings: true; surfaceSignal: true }

    SurfaceLoader { id: ldRaccourcis; host: pill; file: "RaccourcisSurface"; isOpen: pill.raccourcisOpen; settings: true; surfaceSignal: true }

    SurfaceLoader { id: ldSynchro; host: pill; file: "SynchroSurface"; isOpen: pill.synchroOpen; settings: true; surfaceSignal: true }

    SurfaceLoader { id: ldDisques; host: pill; file: "DisquesSurface"; isOpen: pill.disquesOpen; settings: true; surfaceSignal: true }






    /**
     * OSD state controller only. The visible OSD now lives in its own
     * decoupled popup (surfaces/OsdPopup.qml); this instance stays hidden and
     * just feeds the toast-retire logic.
     */
    Osd {
        id: osd
        s: pill.s
        screenName: pill.screenName
        /** Carte wifi ouverte : ses curseurs luminosité/volume affichent déjà
         *  la valeur, pas de bande OSD dans le pill par-dessus. */
        suppressed: pill.surfaceOpen || pill.held || pill.wifiCardOpen
        expanded: pill.expanded
        visible: false
        enabled: false
    }

    /** Carte de notification : fond légèrement teinté de la couleur de l'appli. */
    Rectangle {
        id: toastTint
        anchors.fill: parent
        radius: Math.min(pill.morphRadius, Math.min(width, height) / 2)
        topLeftRadius: pill.stripBar ? 0 : radius
        topRightRadius: pill.stripBar ? 0 : radius
        visible: opacity > 0.01
        opacity: pill.mode === "toast" ? 1 : 0
        Behavior on opacity { NumberAnimation { duration: Motion.standard } }
        readonly property var cur: Notifs.popups.length > 0 ? Notifs.popups[Notifs.popups.length - 1] : null
        readonly property string tint: cur ? (Notifs.colorFor(cur.appName, cur.desktopEntry) || "") : ""
        gradient: Gradient {
            orientation: Gradient.Horizontal
            GradientStop { position: 0.0; color: toastTint.tint.length ? Qt.alpha(toastTint.tint, 0.16) : "transparent" }
            GradientStop { position: 0.7; color: "transparent" }
        }
    }

    /** Pile visible : les notifications en attente apparaissent comme des
     *  cartes décalées sous la carte affichée. */
    Repeater {
        model: 2
        delegate: Rectangle {
            required property int index
            z: -1 - index
            visible: pill.mode === "toast" && Notifs.popups.length > index + 1
            anchors.horizontalCenter: parent.horizontalCenter
            y: pill.height - 6 * pill.s + index * 7 * pill.s
            width: pill.width - (index + 1) * 28 * pill.s
            height: 13 * pill.s
            radius: height / 2
            opacity: index === 0 ? 0.9 : 0.6
            border.width: 1
            border.color: Qt.alpha(Theme.cream, index === 0 ? 0.22 : 0.14)
            gradient: Gradient {
                GradientStop { position: 0.0; color: Ui.flat ? (Qt.alpha(Theme.cardTop, Ui.material ? 1 : Ui.fillAlpha)) : (Qt.alpha(Theme.cardTop, Ui.material ? 1 : Ui.fillAlpha)) }
                GradientStop { position: 1.0; color: Ui.flat ? (Qt.alpha(Theme.cardTop, Ui.material ? 1 : Ui.fillAlpha)) : (Qt.alpha(Theme.cardBot, Ui.material ? 1 : Ui.fillAlpha)) }
            }
        }
    }

    /** Question de la sauvegarde USB : même mise en scène qu'une notification (fondu, zoom depuis le haut), mais sans minuteur. */
    Loader {
        id: confirmLoader
        active: BackupUsb.confirmPending
        anchors.fill: parent
        anchors.topMargin: 12 * pill.s
        anchors.leftMargin: 16 * pill.s
        anchors.rightMargin: 16 * pill.s
        anchors.bottomMargin: 12 * pill.s
        enabled: pill.mode === "toast"
        readonly property bool shown: pill.mode === "toast" && pill.toastReveal
        opacity: shown ? 1 : 0
        visible: opacity > 0.01
        scale: shown ? 1 : 0.94
        transformOrigin: Item.Top
        Behavior on opacity { NumberAnimation { duration: confirmLoader.shown ? Motion.ms(260) : Motion.ms(110); easing.type: Easing.OutCubic } }
        Behavior on scale { NumberAnimation { duration: confirmLoader.shown ? Motion.ms(320) : Motion.ms(110); easing.type: Easing.OutCubic } }
        sourceComponent: ConfirmToast { s: pill.s }
    }

    Loader {
        id: toastLoader
        active: pill.toastActive && !BackupUsb.confirmPending
        anchors.fill: parent
        anchors.topMargin: 12 * pill.s
        anchors.leftMargin: 16 * pill.s
        anchors.rightMargin: 16 * pill.s
        anchors.bottomMargin: 12 * pill.s
        enabled: pill.mode === "toast"
        readonly property bool shown: pill.mode === "toast" && pill.toastReveal
        opacity: shown ? 1 : 0
        visible: opacity > 0.01
        // Apparition : fondu + zoom depuis le haut de la forme ; disparition : fondu rapide avant que la forme ne se referme.
        scale: shown ? 1 : 0.94
        transformOrigin: Item.Top
        Behavior on opacity { NumberAnimation { duration: toastLoader.shown ? Motion.ms(260) : Motion.ms(110); easing.type: Easing.OutCubic } }
        Behavior on scale { NumberAnimation { duration: toastLoader.shown ? Motion.ms(320) : Motion.ms(110); easing.type: Easing.OutCubic } }
        layer.enabled: opacity > 0.01 && opacity < 0.98
        layer.effect: MultiEffect { blurEnabled: true; blurMax: 28; blur: 1 - toastLoader.opacity }

        sourceComponent: Item {
            implicitHeight: pill.stripBar ? toastStrip.implicitHeight : toastContent.implicitHeight
            readonly property real preferredW: pill.stripBar ? 0 : toastContent.preferredW

            Toast {
                id: toastContent
                visible: !pill.stripBar
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.top: parent.top
                s: pill.s
                live: pill.mode === "toast" && !pill.stripBar
                notif: Notifs.popups.length > 0 ? Notifs.popups[Notifs.popups.length - 1] : null
            }

            // Bande et Bande minimale : la notification de ukishima.
            ToastStrip {
                id: toastStrip
                visible: pill.stripBar
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.top: parent.top
                s: pill.s
                live: pill.mode === "toast" && pill.stripBar
                notif: Notifs.popups.length > 0 ? Notifs.popups[Notifs.popups.length - 1] : null
            }

        }
    }

    /**
     * Standalone quick-record source chooser. Driven by the SUPER+D keybind with
     * no recorder surface open: it grows the pill on the focused monitor only
     * (mode "quickChoose") and offers the same Screen and Window / Region picks as
     * the surface. Screen with one monitor resolves at once; several monitors flip
     * to the inline sub-choice. A pick fires ScreenRec.prepareScreen / prepareWindow
     * → targetReady → the central countdown, then closes.
     */
    QuickChooser { id: quickChooser; pill: pill }

    /**
     * Standalone pre-roll countdown toast. Shown at the pill top on the focused
     * monitor when the central countdown runs and the recorder surface is closed
     * (mode "quickCount"): a big flame-glow numeral over a small "GET READY" label.
     * Tapping cancels. The surface's own in-bar countdown covers the surface case.
     */
    Item {
        id: quickCount
        anchors.fill: parent
        enabled: pill.mode === "quickCount"
        opacity: pill.mode === "quickCount" ? Math.pow(pill.morphCloseness, 1.3) : 0
        visible: opacity > 0.01
        Behavior on opacity {
            NumberAnimation { duration: Motion.standard; easing.type: Motion.easeStandard }
        }

        Column {
            anchors.centerIn: parent
            spacing: 1 * pill.s

            Text {
                anchors.horizontalCenter: parent.horizontalCenter
                text: ScreenRec.countdown
                color: Theme.flameGlow
                font.family: Theme.font
                font.pixelSize: 28 * pill.s
                font.weight: Font.ExtraBold
                font.features: { "tnum": 1 }
            }
            Text {
                anchors.horizontalCenter: parent.horizontalCenter
                text: "PREPARATION"
                color: Theme.dim
                font.family: Theme.font
                font.pixelSize: 10 * pill.s
                font.weight: Font.Bold
                font.capitalization: Font.AllUppercase
                font.letterSpacing: 1.6 * pill.s
            }
        }

        MouseArea {
            anchors.fill: parent
            cursorShape: Qt.PointingHandCursor
            onClicked: ScreenRec.cancel()
        }
    }


    /** Progression discrète des transferts : une fine ligne sur le bord bas de l'île au repos / au survol. */
    ProgressLine {
        id: xferLine
        z: 55
        readonly property bool on: Flags.xferIsland && pill.stripBar && Activity.count > 0 && Activity.allProgress >= 0
            && (pill.mode === "rest" || pill.mode === "hover") && (!pill.hidden || (pill.stripBar && !Flags.xferHideWithIsland))
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.bottom: parent.bottom
        anchors.bottomMargin: (pill.stripBar ? 1 : 3) * pill.s
        width: parent.width - 2 * (pill.stripBar ? 14 : 16) * pill.s
        s: pill.s
        frac: on ? Activity.allProgress : -1
        opacity: on ? 0.9 : 0
        Behavior on opacity { NumberAnimation { duration: Motion.fast } }
    }

    // ── Barre fine : un point orange sur le bord bas de la pilule (la partie qui reste visible quand l'île est repliée) si la sauvegarde est en retard.
    Item {
        id: liveEdge
        readonly property bool on: pill.dlPanelOn && pill.stripBar
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.bottom: parent.bottom
        height: 4 * pill.s
        z: 50
        visible: on && Activity.backupLate
        opacity: visible ? 1 : 0
        Behavior on opacity { NumberAnimation { duration: Motion.ms(200) } }

        // Sauvegarde en retard : petit point, seulement quand aucun transfert n'occupe le filet.
        Rectangle {
            visible: Activity.backupLate
            anchors.horizontalCenter: parent.horizontalCenter
            anchors.bottom: parent.bottom
            anchors.bottomMargin: 1 * pill.s
            width: 6 * pill.s
            height: width
            radius: width / 2
            color: Theme.stateMid
        }
    }
}
