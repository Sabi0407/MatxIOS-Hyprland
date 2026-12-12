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
    readonly property bool fullscreenAllowed: toastActive || batteryAlertPct > 0 || authOpen || wallpaperOpen

    readonly property bool held: pinned || forcePinned
    readonly property bool mixerOpen: false  // surface Mixer supprimée
    readonly property bool calendarOpen: surface === "calendar"
    readonly property bool overviewOpen: surface === "overview"
    readonly property bool launcherOpen: surface === "launcher"
    readonly property bool clipboardOpen: surface === "clipboard"
    readonly property bool wallpaperOpen: surface === "wallpaper"
    readonly property bool powerOpen: surface === "power"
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
    readonly property bool settingsLike: updateOpen || apercuOpen || alertesOpen || raccourcisOpen || synchroOpen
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
    /** Téléchargement, copie ou archivage en cours (pas les torrents, qui durent des heures) : l'île reste ouverte pour montrer le nom, les minutes et la ligne de progression (ondulée en Material) au lieu de se replier en encoche. */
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
        var sl = Spaces.list;
        for (var j = 0; j < sl.length; j++)
            if (sl[j] && sl[j].id === id)
                return sl[j].name;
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
    readonly property bool taskTagShown: ArchMenu.tagShown && pill.specialView === "" && !pill.hiddenTagShown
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
    readonly property real stripGap: 16 * s

    // Géométrie de la Bande (ukishima) : pochette + barres quand une musique joue, chrono d'enregistrement,
    // heure, espace actif, signal wifi, batterie. Pas de titre, de jour ni de clavier. La Bande minimale
    // (stripmin) ne garde que l'heure.
    readonly property real stripArtW: 22 * s
    readonly property real stripRecW: 9 * s + 6 * s + stripRecTime.implicitWidth
    /** Média dans la pilule (aussi en Barre fine) : lecteur MPRIS, ou lecture Jellyfin vue par le serveur. */
    readonly property bool stripMedia: Players.has || JellyNow.active
    /** Logo de l'appli qui joue, à la place de la pochette : jellyfin, youtube, mpv, telegram, spotify, vlc ("" = inconnu : pochette / icône). */
    readonly property string stripBrand: Players.has ? Players.brand : (JellyNow.active ? "jellyfin" : "")
    readonly property color stripBrandColor: Theme.cream   // logos de marque monochromes
    readonly property real stripFixedW: stripTime.implicitWidth + (stripMin ? 0
        : stripWs.implicitWidth + stripSig.implicitWidth + (Battery.present ? stripBat.implicitWidth : 0))

    readonly property real stripFaceW: {
        let w = 2 * stripPad + stripFixedW + (stripMin ? 0 : (Battery.present ? 3 : 2) * stripGap);
        if (stripMedia) {
            w += stripArtW + stripGap;
        }
        if (ScreenRec.recording) w += stripRecW + stripGap;
        if (stripTray.visible) w += stripTray.implicitWidth + stripGap;
        if (MicUse.active || Camera.inUse) w += stripDots.implicitWidth + stripGap;
        if (stripEta.visible) w += stripEta.width + stripGap;
        return w;
    }
    /** Bande : le début de Jellysync est collé à gauche de l'encoche, le débit (avec le VPN) à droite. */
    readonly property real stripLeftW: 0
    readonly property real hoverPad: 20 * s
    /** Carte de survol V2 sans aucune lecture : elle se resserre sur le bloc heure + semaine (marges de 22 px), qui se retrouve centré. */
    readonly property bool hoverNoMedia: v2 && !Players.has && !JellyNow.active
    readonly property real hoverW: v2 ? (hoverNoMedia ? hoverRightW + 44 * s : 660 * s) : hoverRow.implicitWidth + 2 * hoverPad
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
            ScreenRec.prepareWindow();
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
     */
    Process {
        id: sleepWatcher
        running: true
        command: ["dbus-monitor", "--system",
            "type='signal',sender='org.freedesktop.login1',member='PrepareForSleep'"]
        stdout: SplitParser {
            onRead: (line) => {
                if (line.indexOf("boolean false") >= 0) {
                    sysClock.enabled = false;
                    sysClock.enabled = true;
                }
            }
        }
        onExited: () => sleepWatcher.running = true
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
        ? Qt.size(Math.max(restW, stripFaceW, agendaShown ? agendaTag.implicitWidth + 40 * s : 0, tagW), restH)
        : Qt.size(Math.max(restMinW, restRow.implicitWidth + 36 * s, agendaShown ? agendaTag.implicitWidth + 40 * s : 0, tagW), restH)
    /** Largeur du témoin affiché à la place de l'heure (scratchpad ouvert ou fenêtre masquée) : sans elle, un nom long
     *  (« Qbittorrent ») dépassait de l'île dès que l'heure, plus étroite sans secondes, ne suffisait plus à le contenir. */
    readonly property real tagW: specialTag.visible ? specialTag.implicitWidth + 40 * s
        : (hiddenTag.visible ? hiddenTag.implicitWidth + 40 * s : (taskTag.visible ? taskTag.implicitWidth + 40 * s : 0))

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

    width: targetW
    height: targetH

    /**
     * How settled the pill is into its target geometry: 0 while the morph is far
     * away, 1 once it arrives. Content opacities key off this, not their own
     * timers, so a surface fades in as the pill reaches full size, never over a
     * half-grown pill.
     */
    readonly property real morphCloseness: {
        const d = Math.max(Math.abs(width - targetW), Math.abs(height - targetH));
        return 1 - Math.min(1, d / (110 * s));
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

    Behavior on width { NumberAnimation { id: morphAnimW; duration: pill.hoverHop ? Motion.glide : (pill.mode === "toast" ? Motion.toastMorph : Motion.morph); easing.type: Motion.easeMorph; easing.bezierCurve: pill.mode === "toast" ? Motion.toastCurve : Motion.morphCurve } }
    /** Duration à 0 pendant Notifs.clearing : quand le centre de
     *  notifications (Link) est ouvert et qu'on fait "Tout effacer",
     *  Notifs.groups rétrécit une fois par notification fermée (chacune fait
     *  un aller-retour avec le démon) — sans ce garde-fou, tout le corps de
     *  l'île rejouait ce morph à chaque suppression et tremblait au lieu de
     *  se réajuster une seule fois. */
    Behavior on height { NumberAnimation { id: morphAnimH; duration: Notifs.clearing ? 0 : (pill.hoverHop ? Motion.glide : (pill.mode === "toast" ? Motion.toastMorph : Motion.morph)); easing.type: Motion.easeMorph; easing.bezierCurve: pill.mode === "toast" ? Motion.toastCurve : Motion.morphCurve } }
    Behavior on morphRadius { NumberAnimation { id: morphAnimR; duration: pill.hoverHop ? Motion.glide : (pill.mode === "toast" ? Motion.toastMorph : Motion.morph); easing.type: Motion.easeMorph; easing.bezierCurve: pill.mode === "toast" ? Motion.toastCurve : Motion.morphCurve } }

    /**
     * True while any morph axis animates. The body's effect layer (live drop
     * shadow) re-renders its offscreen buffer at every size step, on every
     * monitor, so it is the top per-frame cost of a morph; dropping the shadow
     * mid-flight and restoring it on settle keeps the morph cheap (issue #20).
     */
    readonly property bool morphing: morphAnimW.running || morphAnimH.running || morphAnimR.running

    /**
     * Bulle wifi indépendante accrochée au bord droit du pill — son propre
     * module, pas un enfant de Row, pour qu'elle ne fasse jamais grossir ou
     * rétrécir le pill lui-même. Toujours visible tant qu'un périphérique
     * wifi existe, hover ou pas.
     */
    Rectangle {
        id: wifiBubble
        readonly property bool shown: !pill.fullscreenMon && pill.wifiDev !== null && !pill.stripBar && !pill.v2
        property real bubR: (wifiBubbleArea.containsMouse ? (Ui.liquid ? 17 : 15) : (Ui.liquid ? 14 : 12)) * pill.s
        // Tailles et positions en pixels entiers (le facteur 1,1 donnait des diamètres fractionnaires : contour flou ou crénelé).
        width: Math.round(bubR) * 2
        height: width
        radius: width / 2
        x: Math.round(pill.width + 20 * pill.s)
        /** Ancrée au sommet (pas au centre vertical) : le pill grandit vers le
         *  bas quand l'île se déplie, donc un centrage vertical aurait fait
         *  glisser la bulle avec lui. Le décalage garde le même centre que sur
         *  le pill au repos (restH / 2), quelle que soit la taille de bubR. */
        anchors.top: parent.top
        anchors.topMargin: Math.round(pill.restH / 2 - bubR)
        visible: opacity > 0.01
        opacity: shown ? 1 : 0
        border.width: 1.5
        border.color: Ui.liquid ? "transparent" : Ui.edge
        GlassRim {}
        gradient: Gradient {
            GradientStop { position: 0.0; color: Ui.liquid ? Ui.glassTop : (Ui.flat ? (Qt.alpha(Theme.cardTop, Ui.material ? 1 : Ui.fillAlpha)) : (Qt.alpha(Theme.cardTop, Ui.material ? 1 : Ui.fillAlpha))) }
            GradientStop { position: 1.0; color: Ui.liquid ? Ui.glassBot : (Ui.flat ? (Qt.alpha(Theme.cardTop, Ui.material ? 1 : Ui.fillAlpha)) : (Qt.alpha(Theme.cardBot, Ui.material ? 1 : Ui.fillAlpha))) }
        }
        Behavior on bubR { NumberAnimation { duration: Motion.fast; easing.type: Motion.easeStandard } }
        Behavior on opacity { NumberAnimation { duration: Motion.standard } }

        WifiGlyph {
            anchors.centerIn: parent
            s: pill.s * (Ui.liquid ? 1.17 : 1)
            level: pill.wifiLevel
            on: pill.wifiOn
            stroke: 1.7
        }

        MouseArea {
            id: wifiBubbleArea
            anchors.fill: parent
            /**
             * Étendue à gauche exactement de l'écart pill-bulle (20 * pill.s,
             * voir wifiBubble.x plus haut) : sans ça, le masque d'entrée déjà
             * étendu laisse pillHoverHandler voir le curseur traverser cet
             * écart avant d'atteindre le cercle de la bulle, donc
             * pill.wifiHoverActive reste faux un instant et le pill gonfle en
             * mode hover le temps de cette frame. Faire coïncider la zone
             * cliquable avec l'écart fait basculer les deux ensemble à la
             * même frontière, ce qui règle la course.
             */
            anchors.margins: -20 * pill.s
            enabled: wifiBubble.shown
            hoverEnabled: true
            acceptedButtons: Qt.LeftButton | Qt.RightButton
            cursorShape: Qt.PointingHandCursor
            onClicked: (e) => {
                if (e.button === Qt.RightButton) {
                    if (typeof Networking !== "undefined" && Networking)
                        Networking.wifiEnabled = !Networking.wifiEnabled;
                    return;
                }
                pill.setWifiCardView("wifi");
            }
        }
    }

    /**
     * Anneau de pourcentage de batterie autour de [[wifiBubble]], couleur
     * dynamique selon le palier (subtle >=30%, orange 15-29%, rouge
     * clignotant <=14%, flameGlow en charge) — même technique d'arc canvas
     * que les cadrans de [[SysmonSurface]]. Suit le rayon de hover de la
     * bulle pour toujours rester juste à l'extérieur du cercle, hover ou pas.
     * En charge, une comète tourne sur l'anneau pour montrer l'activité.
     */
    Canvas {
        id: batteryRing
        // Suit la bulle wifi : caché avec elle (pile dans l'île).
        visible: Battery.present && !pill.fullscreenMon && wifiBubble.shown
        anchors.centerIn: wifiBubble
        readonly property real ringR: wifiBubble.bubR + 1.5 + 0.7 * pill.s
        readonly property color ringColor: Battery.charging ? Theme.flameGlow
            : (Battery.critLevel ? Theme.vermLit : (Battery.warnLevel ? Theme.flameGlow : Theme.subtle))
        // Dessiné deux fois plus grand puis réduit de moitié : le trait fin reste lisse sur les écrans à l'échelle 1.
        width: Math.ceil(ringR + 3.5 * pill.s) * 4
        height: width
        scale: 0.5
        antialiasing: true

        /** Style Material : l'arc ondule et avance pendant la charge, puis s'aplatit en décharge. */
        readonly property bool mat: Ui.material
        property real amp: mat && Battery.charging ? 1.1 * pill.s : 0
        Behavior on amp { NumberAnimation { duration: Motion.morph; easing.type: Easing.OutCubic } }
        onAmpChanged: requestPaint()
        onMatChanged: requestPaint()
        property real phase: 0
        NumberAnimation on phase {
            running: batteryRing.visible && batteryRing.amp > 0.01
            from: 0
            to: 2 * Math.PI
            duration: Motion.ms(1800)
            loops: Animation.Infinite
        }
        onPhaseChanged: requestPaint()

        opacity: 1
        SequentialAnimation on opacity {
            running: Battery.critLevel
            loops: Animation.Infinite
            NumberAnimation { from: 1.0; to: 0.35; duration: Motion.ms(650); easing.type: Easing.InOutSine }
            NumberAnimation { from: 0.35; to: 1.0; duration: Motion.ms(650); easing.type: Easing.InOutSine }
        }

        /** Position de la comète de charge (0..1) le long de la partie
         *  REMPLIE de l'anneau (du haut jusqu'au niveau de batterie), pas
         *  sur le cercle entier : elle montre que ce niveau-là se remplit. */
        property real chargeAngle: 0
        NumberAnimation on chargeAngle {
            running: Battery.charging
            loops: Animation.Infinite
            from: 0; to: 1
            duration: Motion.ms(1600)
        }
        onChargeAngleChanged: requestPaint()

        onRingRChanged: requestPaint()
        onRingColorChanged: requestPaint()
        Component.onCompleted: requestPaint()
        Connections {
            target: Battery
            function onPctChanged() { batteryRing.requestPaint() }
            function onChargingChanged() { batteryRing.requestPaint() }
        }
        /** Filet de sécurité : certains contrôleurs embarqués ne remontent une
         *  mise à jour UPower que toutes les quelques minutes en décharge (ils
         *  sont bien plus réactifs en charge), ce qui donne l'impression que
         *  "l'anneau se fige après débranchement". Un repaint périodique peu
         *  coûteux corrige ça sans dépendre de la fréquence réelle des
         *  remontées de ce matériel. */
        Timer {
            interval: 15000
            running: batteryRing.visible
            repeat: true
            onTriggered: batteryRing.requestPaint()
        }

        onPaint: {
            const ctx = getContext("2d");
            ctx.reset();
            ctx.scale(2, 2);
            const cx = width / 4;
            const cy = height / 4;
            ctx.lineCap = "round";
            ctx.lineWidth = 1.4 * pill.s;
            ctx.strokeStyle = Qt.alpha(Theme.wash, 0.18);
            ctx.beginPath();
            ctx.arc(cx, cy, ringR, 0, Math.PI * 2, false);
            ctx.stroke();
            const v = Math.max(0, Math.min(100, Battery.pct));
            // Trace l'arc de a0 à a1 : cercle lisse, ou ondulé en Material (9 lobes, ancrés au haut de l'anneau).
            const arcPath = function (a0, a1) {
                if (amp < 0.05) { ctx.arc(cx, cy, ringR, a0, a1, false); return; }
                const steps = Math.max(8, Math.ceil((a1 - a0) / (Math.PI * 2) * 180));
                for (let i = 0; i <= steps; i++) {
                    const a = a0 + (a1 - a0) * i / steps;
                    const r = ringR + amp * Math.sin(9 * (a + Math.PI / 2) - phase);
                    if (i === 0) ctx.moveTo(cx + r * Math.cos(a), cy + r * Math.sin(a));
                    else ctx.lineTo(cx + r * Math.cos(a), cy + r * Math.sin(a));
                }
            };
            if (v > 0.5) {
                ctx.strokeStyle = ringColor;
                if (mat) ctx.lineWidth = 1.9 * pill.s;
                ctx.beginPath();
                // Remplissage dans les deux sens : l'arc part du haut et s'étend
                // de chaque côté (moitié de la charge à gauche, moitié à droite),
                // le trou se referme en bas à 100 %.
                const half = Math.PI * v / 100;
                const start = -Math.PI / 2;
                arcPath(start - half, start + half);
                ctx.stroke();
            }
            if (Battery.charging && v > 0.5) {
                // Comète sur l'arc rempli seulement : elle part de l'extrémité
                // gauche, traverse l'arc jusqu'à l'extrémité droite, puis recommence.
                const span = Math.PI * 2 * v / 100;
                const cometLen = Math.min(0.5, span * 0.35);
                const top = -Math.PI / 2 - span / 2;
                const head = top + cometLen + chargeAngle * Math.max(0, span - cometLen);
                ctx.strokeStyle = Theme.cream;
                ctx.beginPath();
                arcPath(head - cometLen, head);
                ctx.stroke();
            }
        }
    }

    /**
     * Anneau d'avancement de la lecture autour de la pilule média (même
     * principe que batteryRing autour de la bulle wifi) : piste fine + arc
     * rempli du haut jusqu'à la position courante. Absent pour un direct ou
     * une durée inconnue. Material : l'anneau entier ondule tant que ça joue (onde
     * qui avance, ~15 i/s) et redevient un cercle lisse en pause. Pas de MouseArea : le survol reste à la pilule.
     */
    Canvas {
        id: mediaRing
        z: 2
        visible: mediaBubble.shown && !Players.live && Players.lengthSec > 0 && !pill.fullscreenMon
        anchors.centerIn: mediaBubble
        readonly property real ringR: mediaBubble.bubR + 1.5 + 0.7 * pill.s
        readonly property real frac: Players.lengthSec > 0 ? Math.max(0, Math.min(1, Players.livePos / Players.lengthSec)) : 0
        readonly property color ringColor: !Players.playing ? Theme.subtle : (Ui.material ? Theme.vermLit : pill.mediaTint)
        /** Lecture : l'anneau ENTIER (piste + arc) ondule et l'onde avance ; pause : cercle parfaitement lisse. Indépendant du réglage « Formes ondulées » (qui concerne l'île et ses bulles) : seul le style Material compte. */
        property real amp: Ui.material && Players.playing ? 1.3 * pill.s : 0
        Behavior on amp { NumberAnimation { duration: Motion.morph; easing.type: Easing.OutCubic } }
        property real phase: 0
        /** ~15 images/s seulement tant que ça joue : l'anneau est minuscule, mais une animation continue à 60 i/s forcerait l'île à redessiner sans arrêt. */
        Timer {
            interval: 66
            repeat: true
            running: mediaRing.visible && mediaRing.amp > 0.05
            onTriggered: mediaRing.phase = (mediaRing.phase + 0.16) % (2 * Math.PI)
        }
        // Dessiné deux fois plus grand puis réduit de moitié : le trait fin reste lisse sur les écrans à l'échelle 1.
        width: Math.ceil(ringR + 3.5 * pill.s) * 4
        height: width
        scale: 0.5
        antialiasing: true

        onAmpChanged: requestPaint()
        onPhaseChanged: requestPaint()
        onFracChanged: requestPaint()
        onRingRChanged: requestPaint()
        onRingColorChanged: requestPaint()
        onVisibleChanged: if (visible) requestPaint()
        Component.onCompleted: requestPaint()

        onPaint: {
            const ctx = getContext("2d");
            ctx.reset();
            ctx.scale(2, 2);
            const cx = width / 4;
            const cy = height / 4;
            ctx.lineCap = "round";
            ctx.lineJoin = "round";
            // Trace de a0 à a1 : cercle lisse, ou ondulé (9 lobes ancrés au haut de l'anneau, qui avancent avec la phase).
            const path = function (a0, a1) {
                if (amp < 0.05) { ctx.arc(cx, cy, ringR, a0, a1, false); return; }
                const steps = Math.max(8, Math.ceil((a1 - a0) / (Math.PI * 2) * 180));
                for (let i = 0; i <= steps; i++) {
                    const a = a0 + (a1 - a0) * i / steps;
                    const r = ringR + amp * Math.sin(9 * (a + Math.PI / 2) - phase);
                    if (i === 0) ctx.moveTo(cx + r * Math.cos(a), cy + r * Math.sin(a));
                    else ctx.lineTo(cx + r * Math.cos(a), cy + r * Math.sin(a));
                }
            };
            ctx.lineWidth = 1.4 * pill.s;
            ctx.strokeStyle = Qt.alpha(Theme.wash, 0.18);
            ctx.beginPath();
            path(-Math.PI / 2, -Math.PI / 2 + Math.PI * 2);
            ctx.stroke();
            if (frac < 0.005)
                return;
            ctx.strokeStyle = ringColor;
            if (Ui.material) ctx.lineWidth = 1.9 * pill.s;
            ctx.beginPath();
            // Dans les deux sens, comme l'anneau batterie : l'arc part du haut
            // et s'étend de chaque côté, le trou se referme en bas en fin de lecture.
            path(-Math.PI / 2 - Math.PI * frac, -Math.PI / 2 + Math.PI * frac);
            ctx.stroke();
        }
    }

    /**
     * Capsule média, accrochée au bord GAUCHE du pill (même ancrage au sommet
     * que [[wifiBubble]], pas de glissement quand l'île se déplie) : icône du
     * lecteur, titre et artiste, comme la capsule du débit Jellyfin à droite.
     * Au survol elle ouvre la carte média ; un clic l'épingle.
     * Visible uniquement s'il y a un média (voir pill.hasMedia).
     */
    Rectangle {
        id: mediaBubble
        readonly property bool shown: !pill.fullscreenMon && (pill.hasMediaStable || pill.jellyOnly) && !pill.stripBar && !pill.v2
        // Au-dessus de l'anneau de progression (Canvas déclaré après, qui
        // captait le survol : ni agrandissement, ni mini-capsule).
        z: 3
        property real bubR: (mediaBubbleHover.hovered ? (Ui.liquid ? 17 : 15) : (Ui.liquid ? 14 : 12)) * pill.s
        width: Math.round(bubR) * 2
        Behavior on width { NumberAnimation { duration: Motion.fast; easing.type: Motion.easeStandard } }
        height: Math.round(bubR) * 2
        radius: height / 2
        clip: true
        x: Math.round(-width - 20 * pill.s - pill.stripLeftW)
        anchors.top: parent.top
        anchors.topMargin: Math.round(pill.restH / 2 - bubR)
        visible: opacity > 0.01
        opacity: shown ? 1 : 0
        border.width: 1.5
        border.color: Ui.liquid ? "transparent" : Ui.edge
        /** Style Material : la forme ondule, y compris au survol (voir Capsule.qml / WavyShape.qml). */
        property real waveAmp: Ui.wavy && shown ? 1.3 * pill.s : 0
        Behavior on waveAmp { NumberAnimation { duration: Motion.fast; easing.type: Motion.easeStandard } }
        readonly property bool waving: waveAmp > 0.02
        color: "transparent"
        WavyShape {
            anchors.fill: parent
            visible: mediaBubble.waving
            s: pill.s
            radius: mediaBubble.radius
            fill: Qt.alpha(Theme.cardTop, 1)
            amp: mediaBubble.waveAmp
        }
        // (le liseré de verre est dessiné par le bord intérieur, au-dessus de l'icône)
        gradient: waving ? null : mediaBubbleGlass
        Gradient {
            id: mediaBubbleGlass
            GradientStop { position: 0.0; color: Ui.liquid ? Ui.glassTop : (Ui.flat ? (Qt.alpha(Theme.cardTop, Ui.material ? 1 : Ui.fillAlpha)) : (Qt.alpha(Theme.cardTop, Ui.material ? 1 : Ui.fillAlpha))) }
            GradientStop { position: 1.0; color: Ui.liquid ? Ui.glassBot : (Ui.flat ? (Qt.alpha(Theme.cardTop, Ui.material ? 1 : Ui.fillAlpha)) : (Qt.alpha(Theme.cardBot, Ui.material ? 1 : Ui.fillAlpha))) }
        }
        Behavior on bubR { NumberAnimation { duration: Motion.fast; easing.type: Motion.easeStandard } }
        Behavior on opacity { NumberAnimation { duration: Motion.standard } }

        /** Seulement le logo du lecteur (spotify, youtube, jellyfin, vlc, mpv ; note de musique sinon), à la taille du symbole wifi : titre et artiste sont dans la mini-capsule du survol. */
        GlyphIcon {
            id: mediaInfo
            anchors.centerIn: parent
            // 16 px : le dessin occupe ~80 % de sa boîte, soit la même emprise visuelle que le symbole wifi (~13 px).
            width: (Ui.liquid ? 18 : 16) * pill.s
            height: (Ui.liquid ? 18 : 16) * pill.s
            forceMaterial: true
            name: pill.jellyOnly ? "jellyfin" : (Players.brand || "music")
            color: Ui.material ? ((pill.jellyOnly ? !JellyNow.paused : Players.playing) ? Theme.vermLit : Theme.cream) : ((pill.jellyOnly ? !JellyNow.paused : Players.playing) ? pill.mediaTint : Theme.cream)
            stroke: 2.2
        }
        // Bord de la capsule
        Rectangle {
            anchors.fill: parent
            radius: width / 2
            color: "transparent"
            border.width: 1.5
            border.color: Ui.liquid ? "transparent" : Ui.edge
            GlassRim {}
        }

        /** Survol par HoverHandler et non MouseArea.containsMouse : la
         *  pastille est hors de la forme du pill et un autre élément captait
         *  le survol (la MouseArea ne le voyait jamais → ni agrandissement,
         *  ni mini-capsule). Un HoverHandler le reçoit quoi qu'il y ait
         *  au-dessus. Marge identique à celle de la MouseArea. */
        HoverHandler {
            id: mediaBubbleHover
            margin: 20 * pill.s
            enabled: mediaBubble.shown
            onHoveredChanged: mediaPeekTimer.restart()
        }
        MouseArea {
            id: mediaBubbleArea
            anchors.fill: parent
            /** Même raisonnement que wifiBubbleArea : étendue exactement de
             *  l'écart pill-bulle pour que hover/clic basculent ensemble sans
             *  faire gonfler le pill en mode hover le temps d'une frame. */
            anchors.margins: -20 * pill.s
            enabled: mediaBubble.shown
            hoverEnabled: true
            acceptedButtons: Qt.LeftButton | Qt.RightButton
            cursorShape: Qt.PointingHandCursor
            /** Gauche : affiche / masque la carte média (plus de pause au clic).
             *  Droit : ramène sur la fenêtre du lecteur si on n'y est pas. */
            onClicked: (e) => {
                if (e.button === Qt.RightButton) {
                    pill.focusPlayerWindow();
                    return;
                }
                // Ouverte par le survol : le clic l'épingle ; épinglée : le clic la ferme.
                if (pill.mediaCardOpen && !pill.mediaCardPinned) {
                    pill.mediaCardPinned = true;
                } else {
                    pill.mediaCardOpen = !pill.mediaCardOpen;
                    pill.mediaCardPinned = pill.mediaCardOpen;
                }
            }
            /** Molette : lecteur suivant / précédent quand plusieurs jouent
             *  (remplace l'ancien sélecteur à points de la carte). */
            onWheel: (wheel) => {
                var l = Players.pickable;
                if (l.length < 2)
                    return;
                var i = Math.max(0, l.indexOf(Players.active));
                i = (i + (wheel.angleDelta.y < 0 ? 1 : -1) + l.length) % l.length;
                Players.select(l[i]);
            }
        }
    }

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

    /**
     * Mini-capsule au survol de la pastille (mode compact) : titre, artiste
     * et lecture/pause. Un clic ailleurs dessus ouvre la carte complète.
     */
    property bool mediaPeekOpen: false
    Timer {
        id: mediaPeekTimer
        interval: mediaBubbleHover.hovered ? 260 : 380
        // Survol de la bulle (ou de la carte) : la carte média s'ouvre en zoom ;
        // elle se referme quand le pointeur part, sauf si un clic l'a épinglée.
        onTriggered: {
            const over = mediaBubbleHover.hovered || mediaCardHover.hovered;
            if (over && !pill.mediaCardOpen && mediaBubble.shown)
                pill.mediaCardOpen = true;
            else if (!over && pill.mediaCardOpen && !pill.mediaCardPinned)
                pill.mediaCardOpen = false;
        }
    }
    /** Carte épinglée par un clic : reste ouverte sans survol. */
    property bool mediaCardPinned: false
    onMediaCardOpenChanged: {
        mediaPeekOpen = false;
        if (!mediaCardOpen) mediaCardPinned = false;
    }
    Rectangle {
        id: mediaPeek
        readonly property bool open: pill.mediaPeekOpen && mediaBubble.shown && !pill.mediaCardOpen
        width: Math.min(270 * pill.s, peekRow.implicitWidth + 16 * pill.s)
        height: 36 * pill.s
        radius: height / 2
        x: mediaBubble.x + mediaBubble.width - width
        y: pill.belowY(8 * pill.s, height)
        visible: opacity > 0.01
        opacity: open ? 1 : 0
        scale: open ? 1 : 0.8
        transformOrigin: Item.TopRight
        Behavior on opacity { NumberAnimation { duration: Motion.fast } }
        Behavior on scale { NumberAnimation { duration: Motion.fast; easing.type: Easing.OutBack } }
        border.width: 1.5
        border.color: Ui.liquid ? "transparent" : Ui.edge
        GlassRim {}
        gradient: Gradient {
            GradientStop { position: 0.0; color: Ui.liquid ? Ui.glassTop : (Ui.flat ? (Qt.alpha(Theme.cardTop, Ui.material ? 1 : Ui.fillAlpha)) : (Qt.alpha(Theme.cardTop, Ui.material ? 1 : Ui.fillAlpha))) }
            GradientStop { position: 1.0; color: Ui.liquid ? Ui.glassBot : (Ui.flat ? (Qt.alpha(Theme.cardTop, Ui.material ? 1 : Ui.fillAlpha)) : (Qt.alpha(Theme.cardBot, Ui.material ? 1 : Ui.fillAlpha))) }
        }
        HoverHandler { id: mediaPeekHover; onHoveredChanged: mediaPeekTimer.restart() }
        MouseArea {
            anchors.fill: parent
            enabled: mediaPeek.open
            cursorShape: Qt.PointingHandCursor
            onClicked: pill.mediaCardOpen = true
        }
        Row {
            id: peekRow
            x: 12 * pill.s
            anchors.verticalCenter: parent.verticalCenter
            spacing: 10 * pill.s
            Column {
                anchors.verticalCenter: parent.verticalCenter
                width: Math.min(implicitWidth, 200 * pill.s)
                Text {
                    width: Math.min(implicitWidth, 200 * pill.s)
                    text: pill.jellyOnly ? JellyNow.title : Players.shownTitle
                    elide: Text.ElideMiddle
                    color: Theme.cream
                    font.family: Theme.font
                    font.pixelSize: 10.5 * pill.s
                    font.weight: Font.DemiBold
                }
                Text {
                    width: Math.min(implicitWidth, 200 * pill.s)
                    visible: text.length > 0
                    text: pill.jellyOnly ? JellyNow.sub : Players.artist
                    elide: Text.ElideRight
                    color: Theme.subtle
                    font.family: Theme.font
                    font.pixelSize: 9 * pill.s
                }
            }
            Rectangle {
                anchors.verticalCenter: parent.verticalCenter
                width: 24 * pill.s
                height: 24 * pill.s
                radius: width / 2
                color: pill.mediaTint
                scale: peekPlayArea.pressed ? 0.88 : 1
                Behavior on scale { NumberAnimation { duration: Math.round(90 * Motion.mult) } }
                GlyphIcon {
                    anchors.centerIn: parent
                    width: 11 * pill.s
                    height: 11 * pill.s
                    name: (pill.jellyOnly ? !JellyNow.paused : Players.playing) ? "pause" : "play"
                    color: Theme.cardBot
                }
                MouseArea {
                    id: peekPlayArea
                    anchors.fill: parent
                    anchors.margins: -4 * pill.s
                    enabled: mediaPeek.open && (pill.jellyOnly || (Players.active && Players.active.canTogglePlaying))
                    cursorShape: Qt.PointingHandCursor
                    onClicked: { if (pill.jellyOnly) JellyNow.toggle(); else Players.active.togglePlaying(); }
                }
            }
        }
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

    Rectangle {
        id: mediaCard
        width: 320 * pill.s
        height: mediaCardContent.implicitHeight + 24 * pill.s
        radius: Ui.shape(20) * pill.s
        x: mediaBubble.x - width
        y: pill.belowY(10 * pill.s, height)
        visible: opacity > 0.01
        opacity: (pill.mediaCardOpen && mediaBubble.shown) ? 1 : 0
        // Ouverture « morphing » : la carte jaillit de la pastille (coin
        // haut droit, contre elle) avec un léger rebond.
        scale: (pill.mediaCardOpen && mediaBubble.shown) ? 1 : 0.1
        transformOrigin: Item.TopRight
        Behavior on opacity { NumberAnimation { duration: Motion.fast } }
        Behavior on scale { NumberAnimation { duration: Motion.morph; easing.type: Easing.OutBack; easing.overshoot: 1.35 } }
        HoverHandler {
            id: mediaCardHover
            margin: 6 * pill.s
            enabled: pill.mediaCardOpen
            onHoveredChanged: mediaPeekTimer.restart()
        }
        // Même verre que la carte Wi-Fi : liseré de l'île + reflet haut (plus de contour teinté par la pochette).
        border.width: 1.5
        border.color: Ui.liquid ? "transparent" : Ui.edge
        GlassRim {}
        gradient: Gradient {
            GradientStop { position: 0.0; color: Ui.liquid ? Ui.cardGlassTop : (Ui.flat ? (Qt.alpha(Theme.cardTop, Ui.material ? 1 : Ui.fillAlpha)) : (Qt.alpha(Theme.cardTop, Ui.material ? 1 : Ui.fillAlpha))) }
            GradientStop { position: 1.0; color: Ui.liquid ? Ui.cardGlassBot : (Ui.flat ? (Qt.alpha(Theme.cardTop, Ui.material ? 1 : Ui.fillAlpha)) : (Qt.alpha(Theme.cardBot, Ui.material ? 1 : Ui.fillAlpha))) }
        }

        Column {
            id: mediaCardContent
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.top: parent.top
            anchors.margins: 12 * pill.s

            /** "Version améliorée" : même MediaPanel que la carte wifi, mais
             *  bien plus grande (rien d'autre à partager la carte avec elle
             *  ici), donc la pochette respire davantage. */
            MediaPanel {
                width: parent.width
                panelHeight: 190 * pill.s
                panelRadius: 10 * pill.s
                activeCard: pill.mediaCardOpen
                showVinyl: true
            }
            // Jellyfin seul (rien en MPRIS) : la carte large, affichage seul.
            MediaCardWide {
                width: parent.width
                height: pill.jellyOnly ? 136 * pill.s : 0
                visible: pill.jellyOnly
                remainMinutes: false
            }
        }

        /** Progression de la lecture le long du contour de la carte, même dessin que
         *  [[mediaRing]] : l'arc part du milieu du haut et s'étend des deux côtés
         *  vers le milieu du bas (le trou se referme en fin de lecture). Absent
         *  pour un direct ou une durée inconnue. */
        Canvas {
            id: mediaCardRing
            anchors.fill: parent
            visible: mediaCard.visible && !Players.live && Players.lengthSec > 0
            antialiasing: true
            readonly property real frac: Players.lengthSec > 0 ? Math.max(0, Math.min(1, Players.livePos / Players.lengthSec)) : 0
            readonly property color ringColor: !Players.playing ? Theme.subtle : (Ui.material ? Theme.vermLit : pill.mediaTint)
            onFracChanged: requestPaint()
            onRingColorChanged: requestPaint()
            onWidthChanged: requestPaint()
            onHeightChanged: requestPaint()
            onVisibleChanged: if (visible) requestPaint()
            Component.onCompleted: requestPaint()
            onPaint: {
                const ctx = getContext("2d");
                ctx.reset();
                if (frac < 0.005 || width < 10 || height < 10)
                    return;
                const inset = 0.75;
                const w = width - 2 * inset;
                const h = height - 2 * inset;
                const r = Math.max(1, Math.min(mediaCard.radius - inset, w / 2, h / 2));
                const q = Math.PI * r / 2;
                const tw = (w - 2 * r) / 2;
                const sh = h - 2 * r;
                const bw = w - 2 * r;
                // Segments du contour depuis le milieu du haut, dans le sens horaire.
                const L = [tw, q, sh, q, bw, q, sh, q, tw];
                const P = 2 * tw + 2 * q * 2 + 2 * sh + bw;
                const pt = function (d) {
                    let d2 = ((d % P) + P) % P;
                    let i = 0;
                    while (i < 8 && d2 > L[i]) { d2 -= L[i]; i++; }
                    let x, y, a;
                    switch (i) {
                    case 0: x = w / 2 + d2; y = 0; break;
                    case 1: a = -Math.PI / 2 + d2 / r; x = w - r + r * Math.cos(a); y = r + r * Math.sin(a); break;
                    case 2: x = w; y = r + d2; break;
                    case 3: a = d2 / r; x = w - r + r * Math.cos(a); y = h - r + r * Math.sin(a); break;
                    case 4: x = w - r - d2; y = h; break;
                    case 5: a = Math.PI / 2 + d2 / r; x = r + r * Math.cos(a); y = h - r + r * Math.sin(a); break;
                    case 6: x = 0; y = h - r - d2; break;
                    case 7: a = Math.PI + d2 / r; x = r + r * Math.cos(a); y = r + r * Math.sin(a); break;
                    default: x = r + d2; y = 0;
                    }
                    return [x + inset, y + inset];
                };
                const span = P * frac;
                const steps = Math.max(8, Math.ceil(span / 3));
                ctx.lineCap = "round";
                ctx.lineJoin = "round";
                ctx.lineWidth = (Ui.material ? 2.2 : 1.9) * pill.s;
                ctx.strokeStyle = ringColor;
                ctx.beginPath();
                for (let k = 0; k <= steps; k++) {
                    const p = pt(-span / 2 + span * k / steps);
                    if (k === 0) ctx.moveTo(p[0], p[1]);
                    else ctx.lineTo(p[0], p[1]);
                }
                ctx.stroke();
            }
        }
    }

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

    /** Bulle d'enregistrement (à droite de la bulle wifi) : point rouge qui
     *  pulse (ambre fixe en pause), durée, taille du fichier, puis pause /
     *  reprise et stop. Même fond et même bord que les autres bulles. */
    Rectangle {
        id: recBubble
        readonly property bool shown: !pill.fullscreenMon && ScreenRec.recording
        readonly property bool capHovered: recHover.hovered
        property int row: pill.flowRow("rec")
        HoverHandler { id: recHover }
        x: pill.flowX("rec")
        anchors.top: parent.top
        anchors.topMargin: pill.restH / 2 - height / 2 + row * 34 * pill.s
        height: (Ui.liquid ? 28 : 26) * pill.s
        width: recRow.implicitWidth + 18 * pill.s
        radius: height / 2
        visible: opacity > 0.01
        opacity: shown ? 1 : 0
        Behavior on opacity { NumberAnimation { duration: Motion.standard } }
        border.width: 1.5
        border.color: Ui.liquid ? "transparent" : Ui.edge
        GlassRim {}
        gradient: Gradient {
            GradientStop { position: 0.0; color: Ui.liquid ? Ui.glassTop : (Ui.flat ? (Qt.alpha(Theme.cardTop, Ui.material ? 1 : Ui.fillAlpha)) : (Qt.alpha(Theme.cardTop, Ui.material ? 1 : Ui.fillAlpha))) }
            GradientStop { position: 1.0; color: Ui.liquid ? Ui.glassBot : (Ui.flat ? (Qt.alpha(Theme.cardTop, Ui.material ? 1 : Ui.fillAlpha)) : (Qt.alpha(Theme.cardBot, Ui.material ? 1 : Ui.fillAlpha))) }
        }

        Row {
            id: recRow
            anchors.centerIn: parent
            spacing: 8 * pill.s

            Rectangle {
                id: recDot
                anchors.verticalCenter: parent.verticalCenter
                width: 8 * pill.s
                height: 8 * pill.s
                radius: width / 2
                color: ScreenRec.paused ? Theme.stateMid : Theme.stateBad
                SequentialAnimation on opacity {
                    running: recBubble.shown && !ScreenRec.paused
                    loops: Animation.Infinite
                    NumberAnimation { from: 1; to: 0.25; duration: Motion.ms(700); easing.type: Easing.InOutSine }
                    NumberAnimation { from: 0.25; to: 1; duration: Motion.ms(700); easing.type: Easing.InOutSine }
                    onRunningChanged: if (!running) recDot.opacity = 1
                }
            }
            Text {
                anchors.verticalCenter: parent.verticalCenter
                text: stripFace.recTime
                color: ScreenRec.paused ? Theme.subtle : Theme.cream
                font.family: Theme.font
                font.pixelSize: 11.5 * pill.s
                font.weight: Font.DemiBold
                font.features: { "tnum": 1 }
            }
            Text {
                anchors.verticalCenter: parent.verticalCenter
                text: pill.fmtRecSize(ScreenRec.fileBytes)
                color: Theme.faint
                font.family: Theme.font
                font.pixelSize: 10.5 * pill.s
                font.features: { "tnum": 1 }
            }
            Rectangle { anchors.verticalCenter: parent.verticalCenter; width: 1; height: 12 * pill.s; color: Ui.flat ? "transparent" : Theme.hair }
            Item {
                anchors.verticalCenter: parent.verticalCenter
                width: 14 * pill.s
                height: 14 * pill.s
                GlyphIcon {
                    anchors.centerIn: parent
                    width: 11 * pill.s
                    height: 11 * pill.s
                    name: ScreenRec.paused ? "play-s" : "pause-s"
                    color: recPauseArea.containsMouse ? Theme.cream : Theme.iconDim
                    stroke: 1.8
                }
                MouseArea {
                    id: recPauseArea
                    anchors.fill: parent
                    anchors.margins: -5 * pill.s
                    enabled: recBubble.shown
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: ScreenRec.togglePause()
                }
            }
            Item {
                anchors.verticalCenter: parent.verticalCenter
                width: 14 * pill.s
                height: 14 * pill.s
                Rectangle {
                    anchors.centerIn: parent
                    width: 9 * pill.s
                    height: 9 * pill.s
                    radius: 2 * pill.s
                    color: recStopArea.containsMouse ? Theme.stateBad : Theme.iconDim
                }
                MouseArea {
                    id: recStopArea
                    anchors.fill: parent
                    anchors.margins: -5 * pill.s
                    enabled: recBubble.shown
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: ScreenRec.stop()
                }
            }
        }
    }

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

    Capsule {
        id: jellyInfoBubble
        s: pill.s
        restH: pill.restH
        // Garde sa taille et sa place quand l'île se replie (masquage automatique) : sans cela, la capsule Jellysync se repliait avec l'île
        // en une petite capsule collée au bord, et le débit de l'envoi restait invisible.
        keepOnHide: true
        masked: pill.xferMasked
        shown: jellyBubble.rawShown || pill.jellySummaryShown
        // Carte dépliée depuis la capsule : celle-ci s'efface (comme le débit Internet qui devient la carte), sinon son débit
        // restait visible à travers le verre de la carte.
        // Survol seulement (Réglages › Île) : quasi invisible au repos tant qu'un envoi est actif, pleine au survol — quel que soit l'état de l'île. Le bilan de fin (« 3 fichiers · 8,4 Go ») reste toujours visible ses 10 s.
        opacity: shown && !masked ? (pill.jellyFromInfo && pill.jellyCardVisible ? 0 : (Flags.jellyHoverOnly && !pill.v2 && !pill.jellySummaryShown && !jellyInfoHover.hovered && !pill.hovered && !pill.revealSession && !pill.expanded ? 0.02 : 1)) : 0
        width: jellyInfo.implicitWidth + 18 * pill.s
        Behavior on width { NumberAnimation { duration: Motion.fast; easing.type: Motion.easeStandard } }
        // En haut à gauche de l'écran, dans tous les affichages (coordonnées du pill : bord gauche = -pill.x).
        x: Math.round(-pill.x + (pill.stripBar ? 0 : 16 * pill.s))

        HoverHandler {
            id: jellyInfoHover
            margin: 4 * pill.s
            enabled: jellyInfoBubble.shown
            cursorShape: Qt.PointingHandCursor
        }
        TapHandler {
            acceptedButtons: Qt.LeftButton
            enabled: jellyInfoBubble.shown
            onTapped: {
                if (!Jellysync.active) {
                    pill.jellyHistTab = pill.jellySummaryShown ? "history" : "quarantine";
                    pill.requestSurface("jellyhist");
                    return;
                }
                pill.jellyFromInfo = true;
                if (!pill.jellyCardPinned) pill.jellyCardExpanded = true;
                pill.jellyCardPinned = !pill.jellyCardPinned;
            }
        }
        TapHandler {
            acceptedButtons: Qt.MiddleButton
            enabled: jellyInfoBubble.shown
            onTapped: Jellysync.paused ? Jellysync.resume() : Jellysync.pause()
        }

        Row {
            id: jellyInfo
            anchors.centerIn: parent
            spacing: 4 * pill.s
            GlyphIcon {
                anchors.verticalCenter: parent.verticalCenter
                width: 11 * pill.s
                height: 11 * pill.s
                forceMaterial: true
                name: "jellyfin"
                color: !Jellysync.active && jellyBubble.failures > 0 ? Theme.stateBad
                    : Jellysync.paused ? Theme.iconDim : Theme.cream
                stroke: 1.7
            }
            GlyphIcon {
                visible: Jellysync.current !== null
                anchors.verticalCenter: parent.verticalCenter
                width: 10 * pill.s
                height: 10 * pill.s
                name: Jellysync.paused ? "pause-s" : "arrow-up"
                color: pill.jellySpeedColor
                stroke: 2
            }
            Text {
                visible: Jellysync.current !== null
                anchors.verticalCenter: parent.verticalCenter
                text: Jellysync.paused ? "pause" : NetSpeed.fmt(pill.jellySpeedNow * 1048576)
                color: Theme.cream
                font.family: Theme.font
                font.pixelSize: 10.5 * pill.s
                font.weight: Font.DemiBold
                font.features: { "tnum": 1 }
            }
            Text {
                visible: Jellysync.current !== null
                anchors.verticalCenter: parent.verticalCenter
                text: "·"
                color: Theme.faint
                font.family: Theme.font
                font.pixelSize: 10.5 * pill.s
            }
            Text {
                visible: Jellysync.current !== null
                anchors.verticalCenter: parent.verticalCenter
                text: Jellysync.current ? Math.min(100, Math.max(0, Math.floor(Jellysync.current.pct))) + " %" : ""
                color: Theme.subtle
                font.family: Theme.font
                font.pixelSize: 10.5 * pill.s
                font.features: { "tnum": 1 }
            }
            Text {
                visible: jellyEta.shown
                anchors.verticalCenter: parent.verticalCenter
                text: "· " + jellyEta.text
                color: jellyEta.lastMinute ? Theme.stateGood : Theme.subtle
                font.family: Theme.font
                font.pixelSize: 10.5 * pill.s
                font.weight: jellyEta.lastMinute ? Font.DemiBold : Font.Normal
                font.features: { "tnum": 1 }
            }
            // Envoi actif mais rien en cours (file en attente), ou plus que des échecs
            Text {
                visible: pill.jellySummaryShown
                anchors.verticalCenter: parent.verticalCenter
                text: pill.jellySummaryText
                color: Theme.stateGood
                font.family: Theme.font
                font.pixelSize: 10.5 * pill.s
                font.weight: Font.DemiBold
                font.features: { "tnum": 1 }
            }
            Text {
                visible: Jellysync.current === null && !pill.jellySummaryShown
                anchors.verticalCenter: parent.verticalCenter
                text: jellyBubble.failures > 0 && !Jellysync.active
                    ? jellyBubble.failures + (jellyBubble.failures > 1 ? " échecs" : " échec") : "en attente"
                color: jellyBubble.failures > 0 && !Jellysync.active ? Theme.stateBad : Theme.subtle
                font.family: Theme.font
                font.pixelSize: 10.5 * pill.s
                font.weight: Font.DemiBold
            }
            // Échecs en plus d'un envoi en cours
            Text {
                visible: Jellysync.current !== null && jellyBubble.failures > 0
                anchors.verticalCenter: parent.verticalCenter
                text: "· " + jellyBubble.failures + (jellyBubble.failures > 1 ? " échecs" : " échec")
                color: Theme.stateBad
                font.family: Theme.font
                font.pixelSize: 10.5 * pill.s
            }
        }
    }

    // Bulles de l'île : voir components/IslandBubbles.qml (placement et bulles de la chaîne).
    IslandBubbles { id: bubbleLayer; host: pill; width: pill.width; height: pill.height }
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
    readonly property bool netWanted: !pill.fullscreenMon && Flags.netSpeedOn && NetSpeed.iface.length > 0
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
    readonly property real jellySpeedNow: (!Jellysync.current || Jellysync.paused) ? 0
        : Jellysync.speedMBps(Jellysync.current.speed)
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
    readonly property bool jellyHoverActive: jellyCardHover.hovered || jellyInfoHover.hovered
    property bool jellyCardOpen: false
    /** Clic sur la bulle : la carte reste ouverte (même souris partie)
     *  jusqu'à un nouveau clic. */
    property bool jellyCardPinned: false
    /** Bouton "Plus" de la carte de transfert : carte plus large + panneau
     *  (reste à envoyer, fin estimée, total du jour, puis onglets File /
     *  Historique / Quarantaine). */
    property bool jellyCardExpanded: false
    function jellyFmtDuration(sec) {
        if (!(sec > 0) || !isFinite(sec)) return "—";
        var h = Math.floor(sec / 3600), m = Math.round((sec % 3600) / 60);
        if (m === 60) { h++; m = 0; }
        return h > 0 ? h + " h " + (m < 10 ? "0" : "") + m : Math.max(1, m) + " min";
    }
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

    Rectangle {
        id: jellyCard
        // Île repliée (masquage automatique) : la carte garde sa taille et sa place, comme la capsule (sinon elle s'ouvrait réduite de
        // moitié et remontée hors de l'écran avec l'île, donc invisible au survol).
        transform: [
            Scale {
                origin.x: pill.width / 2 - jellyCard.x
                origin.y: -jellyCard.y
                xScale: 1 / Math.max(0.1, pill.hideScale)
                yScale: xScale
            },
            Translate { y: -pill.hideShift / Math.max(0.1, pill.hideScale) }
        ]
        readonly property real fullW: (pill.jellyCardExpanded ? 380 : 330) * pill.s
        readonly property real fullH: jellyCardContent.implicitHeight + 28 * pill.s
        // Dépliée depuis le débit : part de la taille de la capsule (morph sur place) ; sinon volet détaché d'origine.
        width: pill.jellyFromInfo && !pill.jellyCardVisible ? jellyInfoBubble.width : fullW
        Behavior on width { NumberAnimation { duration: Motion.fast; easing.type: Motion.easeStandard } }
        height: pill.jellyFromInfo && !pill.jellyCardVisible ? jellyInfoBubble.baseH : fullH
        Behavior on height { NumberAnimation { duration: Motion.fast; easing.type: Motion.easeStandard } }
        clip: pill.jellyFromInfo
        radius: pill.jellyFromInfo && !pill.jellyCardVisible ? jellyInfoBubble.radius : 20 * pill.s
        Behavior on radius { NumberAnimation { duration: Motion.fast; easing.type: Motion.easeStandard } }
        // Dépliée depuis la capsule : alignée sur son bord gauche, elle s'étend vers la droite.
        x: Math.min(jellyInfoBubble.x, pill.screenW - pill.x - 16 * pill.s - width)
        y: pill.jellyFromInfo ? jellyInfoBubble.y : pill.belowY(10 * pill.s, height)
        visible: opacity > 0.01
        opacity: pill.jellyCardVisible ? 1 : 0
        scale: pill.jellyFromInfo ? 1 : (pill.jellyCardVisible ? 1 : 0.9)
        transformOrigin: Item.TopLeft
        Behavior on opacity { NumberAnimation { duration: Motion.fast } }
        Behavior on scale { NumberAnimation { duration: Motion.fast; easing.type: Motion.easeStandard } }
        border.width: 1.5
        border.color: Ui.liquid ? "transparent" : Ui.edge
        GlassRim {}
        gradient: Gradient {
            // Plancher de 60 % d'opacité (comme la carte du débit Internet dépliée) : la carte est dense et ne laisse plus
            // transparaître la capsule en dessous.
            GradientStop { position: 0.0; color: Ui.liquid ? Ui.cardGlassTop : (Qt.alpha(Theme.cardTop, Ui.material ? 1 : Math.max(Ui.fillAlpha, 0.6))) }
            GradientStop { position: 1.0; color: Ui.liquid ? Ui.cardGlassBot : (Qt.alpha(Ui.flat ? Theme.cardTop : Theme.cardBot, Ui.material ? 1 : Math.max(Ui.fillAlpha, 0.6))) }
        }

        HoverHandler { id: jellyCardHover }

        // Balayage lumineux à l'ouverture (verre liquide), le même que la capsule du débit Internet / ProtonVPN au survol.
        property real sheenP: 0
        Connections {
            target: pill
            function onJellyCardVisibleChanged() {
                if (!pill.jellyCardVisible) return;
                if (Ui.liquid) jellySheenAnim.restart();
                else if (Ui.material) jellyRipple.play(jellyInfoBubble.width / 2, jellyInfoBubble.baseH / 2);
            }
        }
        // Material : couche d'état + ondulation depuis la capsule, comme le débit Internet / ProtonVPN.
        MaterialRipple {
            id: jellyRipple
            radius: jellyCard.radius
            hovered: pill.jellyCardVisible && pill.jellyHoverActive
            stateAlpha: Theme.deep ? 0 : 0.10
        }
        NumberAnimation { id: jellySheenAnim; target: jellyCard; property: "sheenP"; from: 0; to: 1; duration: Motion.ms(700); easing.type: Easing.InOutQuad }
        Rectangle {
            readonly property real span: Math.max(0, jellyCard.width - 2 * jellyCard.radius - width)
            visible: Ui.liquid && jellyCard.sheenP > 0 && jellyCard.sheenP < 1 && span > 0
            x: jellyCard.radius + jellyCard.sheenP * span
            y: 2 * pill.s
            width: 26 * pill.s
            height: jellyCard.height - 4 * pill.s
            opacity: Math.sin(jellyCard.sheenP * Math.PI) * 0.9
            gradient: Gradient {
                orientation: Gradient.Horizontal
                GradientStop { position: 0.0; color: Qt.alpha(Ui.sheen, 0) }
                GradientStop { position: 0.5; color: Qt.alpha(Ui.sheen, 0.45) }
                GradientStop { position: 1.0; color: Qt.alpha(Ui.sheen, 0) }
            }
        }

        JellyCardBody {
            id: jellyCardContent
            pill: pill
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.top: parent.top
            anchors.margins: 14 * pill.s
        }
    }

    /**
     * Alerte batterie faible (voir batteryAlertPct plus haut) : l'île elle-même devient la carte (mode « battalert »), comme une
     * notification ; ne disparaît que sur un clic explicite sur OK — jamais de minuterie d'expiration.
     */
    Item {
        id: batteryAlert
        z: 10
        anchors.horizontalCenter: parent.horizontalCenter
        y: 0
        opacity: pill.mode === "battalert" ? Math.pow(pill.morphCloseness, 1.3) : 0
        visible: opacity > 0.01
        Behavior on opacity { NumberAnimation { duration: Motion.standard; easing.type: Motion.easeStandard } }
        width: 260 * pill.s
        height: batteryAlertContent.implicitHeight + 24 * pill.s

        Column {
            id: batteryAlertContent
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.top: parent.top
            anchors.margins: 12 * pill.s
            spacing: 12 * pill.s

            Row {
                width: parent.width
                spacing: 10 * pill.s

                Rectangle {
                    anchors.verticalCenter: parent.verticalCenter
                    width: 30 * pill.s
                    height: 30 * pill.s
                    radius: width / 2
                    color: Theme.vermLit

                    GlyphIcon {
                        anchors.centerIn: parent
                        width: 16 * pill.s
                        height: 16 * pill.s
                        name: "battery-low"
                        color: Theme.cream
                        stroke: 1.9
                    }
                }

                Column {
                    width: parent.width - 40 * pill.s
                    anchors.verticalCenter: parent.verticalCenter
                    spacing: 2 * pill.s

                    Text {
                        text: pill.batteryAlertTitle
                        color: Theme.cream
                        font.family: Theme.font
                        font.pixelSize: 12.5 * pill.s
                        font.weight: Font.DemiBold
                    }
                    Text {
                        width: parent.width
                        text: pill.batteryAlertPct + "% restant"
                        color: Theme.subtle
                        font.family: Theme.font
                        font.pixelSize: 10 * pill.s
                        elide: Text.ElideRight
                    }
                }
            }

            Rectangle {
                width: parent.width
                height: 30 * pill.s
                radius: 12 * pill.s
                color: batteryAlertOkArea.containsMouse ? Theme.frameBorder : Theme.frameBg
                border.width: 1
                border.color: Theme.frameBorder

                Text {
                    anchors.centerIn: parent
                    text: "OK"
                    color: Theme.cream
                    font.family: Theme.font
                    font.weight: Font.DemiBold
                    font.pixelSize: 11 * pill.s
                }
                MouseArea {
                    id: batteryAlertOkArea
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: {
                        pill.ackFloor = pill.batteryAlertPct;
                        pill.batteryAlertPct = 0;
                    }
                }
            }
        }
    }

    /**
     * Un des 3 paliers de bande passante (voir Jellysync.setEverythingPriority,
     * qui pilote à la fois le fichier en cours et toute la file). Simple
     * clic, pas de confirmation : ça ne supprime rien, juste un réglage
     * réversible en un clic.
     */
    component BulkPrioBtn: Rectangle {
        id: bbtn
        required property string label
        required property string prio
        // Vrai quand ce palier est déjà actif — l'état "enfoncé" sert de
        // confirmation visuelle après un clic, pas seulement le hover
        // passager (voir le binding "selected" à chaque site d'appel).
        property bool selected: false
        signal picked(string prio)

        height: 30 * pill.s
        radius: height / 2
        // Theme.frameBg porte déjà sa propre transparence (alpha 0.055,
        // voir Theme.qml) : le réaliaser à 0.9 ici écrasait cette subtilité
        // et donnait un pavé quasi opaque couleur crème — visible comme
        // "blanc" sur un fond de carte sombre. Partout ailleurs dans cette
        // DA, Theme.frameBg s'utilise tel quel (voir les boutons de
        // SettingsRow, Launcher, Calendar...), jamais ré-enveloppé.
        color: bbtn.selected ? Qt.alpha(Theme.vermLit, 0.22)
            : (bArea.containsMouse ? Qt.alpha(Theme.vermLit, 0.18) : Theme.frameBg)
        border.width: 1
        border.color: bbtn.selected ? Theme.vermLit
            : (bArea.containsMouse ? Qt.alpha(Theme.vermLit, 0.5) : Theme.frameBorder)
        Behavior on color { ColorAnimation { duration: Motion.fast } }

        Text {
            anchors.centerIn: parent
            text: bbtn.label
            color: (bbtn.selected || bArea.containsMouse) ? Theme.vermLit : Theme.subtle
            font.family: Theme.font
            font.pixelSize: 8.5 * pill.s
            font.weight: Font.DemiBold
        }
        MouseArea {
            id: bArea
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: bbtn.picked(bbtn.prio)
        }
    }

    /**
     * Choix du dossier Jellyfin après un dépôt de fichier(s) vidéo sur l'île
     * (voir dropDropped) : X / Films / Séries / Media2, mêmes catégories que
     * jellysync-watch.sh — une simple copie dans le bon sous-dossier de
     * vers-jelly, le watcher (déjà en service) fait le reste.
     */
    component JellyChoice: Rectangle {
        id: choice
        required property string label
        required property string category
        signal chosen(string category)

        width: (jellyChooserContent.width - 8 * pill.s) / 2
        height: 44 * pill.s
        radius: 12 * pill.s
        color: choiceArea.containsMouse ? Theme.frameBorder : Theme.frameBg
        border.width: 1
        border.color: Theme.frameBorder

        Text {
            anchors.centerIn: parent
            text: choice.label
            color: Theme.cream
            font.family: Theme.font
            font.weight: Font.DemiBold
            font.pixelSize: 11 * pill.s
        }
        MouseArea {
            id: choiceArea
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: choice.chosen(choice.category)
        }
    }

    CardFrame {
        id: jellyChooser
        s: pill.s
        z: 10
        chrome: false
        shown: pill.mode === "jellychoose"
        anchors.horizontalCenter: parent.horizontalCenter
        y: 0
        opacity: pill.mode === "jellychoose" ? Math.pow(pill.morphCloseness, 1.3) : 0
        visible: opacity > 0.01
        Behavior on opacity { NumberAnimation { duration: Motion.standard; easing.type: Motion.easeStandard } }
        width: 260 * pill.s
        height: jellyChooserContent.implicitHeight + 24 * pill.s

        Column {
            id: jellyChooserContent
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.top: parent.top
            anchors.margins: 12 * pill.s
            spacing: 10 * pill.s

            Text {
                width: parent.width
                readonly property bool allFolders: pill.jellyDropFiles.length > 0
                    && pill.jellyDropFiles.every(function(p) {
                        var base = p.substring(p.lastIndexOf("/") + 1);
                        return base.length > 0 && base.indexOf(".") === -1;
                    })
                text: (pill.jellyDropFiles.length > 1
                    ? pill.jellyDropFiles.length + (allFolders ? " dossiers" : " fichiers")
                    : (allFolders ? "1 dossier" : "1 fichier")) + " — vers quel dossier ?"
                color: Theme.cream
                font.family: Theme.font
                font.pixelSize: 12 * pill.s
                font.weight: Font.DemiBold
                wrapMode: Text.WordWrap
            }

            Column {
                width: parent.width
                spacing: 8 * pill.s

                Row {
                    width: parent.width
                    spacing: 8 * pill.s

                    JellyChoice { label: "Perso"; category: "X"; onChosen: (c) => pill.sendJellyFiles(c) }
                    JellyChoice { label: "Films"; category: "Films"; onChosen: (c) => pill.sendJellyFiles(c) }
                }
                Row {
                    width: parent.width
                    spacing: 8 * pill.s

                    JellyChoice { label: "Séries"; category: "Series"; onChosen: (c) => pill.sendJellyFiles(c) }
                    JellyChoice { label: "X 2"; category: "Media2"; onChosen: (c) => pill.sendJellyFiles(c) }
                }
            }

            Text {
                width: parent.width
                text: "Annuler"
                horizontalAlignment: Text.AlignHCenter
                color: Theme.subtle
                font.family: Theme.font
                font.pixelSize: 10.5 * pill.s

                MouseArea {
                    anchors.fill: parent
                    cursorShape: Qt.PointingHandCursor
                    onClicked: { pill.jellyChooserOpen = false; pill.jellyDropFiles = []; }
                }
            }
        }
    }

    /**
     * Après un enregistrement : nommer le clip tout de suite (Entrée), ou
     * garder le nom horodaté (Échap / bouton). Le champ prend le focus
     * clavier (voir keyboardFocus dans shell.qml, pill.recRenameOpen).
     */
    CardFrame {
        id: recRenameCard
        s: pill.s
        z: 10
        chrome: false
        shown: pill.mode === "recrename"
        anchors.horizontalCenter: parent.horizontalCenter
        y: 0
        opacity: pill.mode === "recrename" ? Math.pow(pill.morphCloseness, 1.3) : 0
        visible: opacity > 0.01
        Behavior on opacity { NumberAnimation { duration: Motion.standard; easing.type: Motion.easeStandard } }
        width: 300 * pill.s
        height: recRenameCol.implicitHeight + 28 * pill.s
        onVisibleChanged: if (visible && pill.recRenameOpen) { recNameInput.text = ""; recNameInput.forceActiveFocus(); }

        Column {
            id: recRenameCol
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.top: parent.top
            anchors.margins: 14 * pill.s
            spacing: 10 * pill.s

            Text {
                text: "NOMMER L'ENREGISTREMENT"
                color: Theme.faint
                font.family: Theme.font
                font.pixelSize: 8.5 * pill.s
                font.weight: Font.DemiBold
                font.letterSpacing: 0.6 * pill.s
            }
            Rectangle {
                width: parent.width
                height: 32 * pill.s
                radius: 10 * pill.s
                color: Theme.frameBg
                border.width: 1
                border.color: recNameInput.activeFocus ? Qt.alpha(Theme.vermLit, 0.6) : Theme.frameBorder
                TextInput {
                    id: recNameInput
                    anchors.fill: parent
                    anchors.leftMargin: 10 * pill.s
                    anchors.rightMargin: 10 * pill.s
                    verticalAlignment: TextInput.AlignVCenter
                    clip: true
                    color: Theme.cream
                    selectionColor: Qt.alpha(Theme.vermLit, 0.4)
                    font.family: Theme.font
                    font.pixelSize: 12 * pill.s
                    Keys.onReturnPressed: ScreenRec.renameLast(text)
                    Keys.onEnterPressed: ScreenRec.renameLast(text)
                    Keys.onEscapePressed: ScreenRec.skipRename()
                    Text {
                        anchors.verticalCenter: parent.verticalCenter
                        visible: parent.text.length === 0
                        text: {
                            var f = ScreenRec.renamePending;
                            return f.substring(f.lastIndexOf("/") + 1);
                        }
                        elide: Text.ElideMiddle
                        width: parent.width
                        color: Theme.faint
                        font: parent.font
                    }
                }
            }
            Row {
                width: parent.width
                spacing: 8 * pill.s
                Repeater {
                    model: [["Garder ce nom", false], ["Renommer", true]]
                    delegate: Rectangle {
                        required property var modelData
                        width: (parent.width - 8 * pill.s) / 2
                        height: 28 * pill.s
                        radius: height / 2
                        color: modelData[1] ? Qt.alpha(Theme.vermLit, rnArea.containsMouse ? 0.30 : 0.18)
                                            : (rnArea.containsMouse ? Theme.frameBg : "transparent")
                        border.width: 1
                        border.color: modelData[1] ? Qt.alpha(Theme.vermLit, 0.55) : Theme.frameBorder
                        Text {
                            anchors.centerIn: parent
                            text: modelData[0]
                            color: modelData[1] ? Theme.cream : Theme.subtle
                            font.family: Theme.font
                            font.pixelSize: 11 * pill.s
                            font.weight: Font.DemiBold
                        }
                        MouseArea {
                            id: rnArea
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: parent.modelData[1] ? ScreenRec.renameLast(recNameInput.text) : ScreenRec.skipRename()
                        }
                    }
                }
            }
        }
    }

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
            id: wifiQuickTile
            width: parent ? parent.width : 0
            wifiIcon: true
            wifiLevel: pill.wifiLevel
            on: pill.wifiOn
            // Une seule ligne, sans le mot « Wi-Fi » : le nom du réseau (SSID), « Désactivé » ou « Aucune connexion ».
            // Le nom du réseau (SSID) à la place du mot « Wi-Fi », « Désactivé » ou « Aucune connexion ».
            title: pill.ccV2 ? (!pill.wifiOn ? "Wi-Fi" : (pill.wifiActive ? (pill.wifiActive.name || "Connecté") : "Aucune connexion"))
                : (!pill.wifiOn ? "Désactivé" : (pill.wifiActive ? (pill.wifiActive.name || "Connecté") : "Aucune connexion"))
            subtitle: ""
            /** Force un nouveau scan nmcli sans passer par la sous-page
             *  (voir pill.rescanWifi) : utile pour retrouver un réseau
             *  qui vient d'apparaître sans ouvrir la liste complète. */
            onActivated: pill.setWifiCardView("wifi")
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
            width: parent ? parent.width : 0
            glyph: pill.btOn ? "bluetooth" : "bluetooth-off"
            on: pill.btOn
            // Une seule ligne, sans le mot « Bluetooth » : « Désactivé », ou le nom de l'appareil connecté (« Aucun appareil » sinon).
            title: pill.ccV2 ? "Bluetooth" : (!pill.btOn ? "Désactivé" : (pill.btConnected ? (pill.btConnected.name || "Connecté") : "Aucun appareil"))
            subtitle: pill.ccV2 ? (!pill.btOn ? "" : (pill.btConnected ? (pill.btConnected.name || "Connecté") : "Activé")) : ""
            onActivated: pill.setWifiCardView("bt")
            onAltActivated: { if (pill.btAdapter) pill.btAdapter.enabled = !pill.btAdapter.enabled; }
        }
    }
    Component { id: tc_energy
        QuickTile {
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
            width: parent ? parent.width : 0
            // Cloche barrée quand le silence est actif, cloche normale sinon.
            glyph: Flags.dnd ? "dnd" : "bell"
            on: Flags.dnd
            // Titre court pour tenir en entier dans la tuile (le nom complet est dans l'infobulle des réglages).
            title: "Silence"
            subtitle: Flags.dnd ? "Actif" : (pill.ccV2 ? "" : "Désactivé")
            onActivated: Flags.dnd = !Flags.dnd
        }
    }

    Component { id: tc_presentation
        QuickTile {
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
        if (t === "media") return ccMediaC;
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
    component CcBatteryIcon: Item {
        id: cb
        property color battColor: Battery.pct >= 50 ? Theme.stateGood : (Battery.pct >= 30 ? Theme.stateMid : Theme.stateBad)
        Behavior on battColor { ColorAnimation { duration: Motion.standard } }
        visible: Battery.present
        Item {
            anchors.centerIn: parent
            width: 20 * pill.s
            height: 17 * pill.s
            Rectangle {
                id: cbBody
                anchors.left: parent.left
                anchors.verticalCenter: parent.verticalCenter
                width: 16 * pill.s
                height: 9 * pill.s
                radius: 2 * pill.s
                color: "transparent"
                border.width: 1.3
                border.color: cb.battColor
                Rectangle {
                    anchors.left: parent.left
                    anchors.verticalCenter: parent.verticalCenter
                    anchors.leftMargin: 1.6 * pill.s
                    width: Math.max(0, (parent.width - 3.2 * pill.s) * Math.max(0, Math.min(1, Battery.pct / 100)))
                    height: parent.height - 3.2 * pill.s
                    radius: 1 * pill.s
                    color: cb.battColor
                    visible: !Battery.charging
                }
                GlyphIcon {
                    anchors.centerIn: parent
                    visible: Battery.charging
                    width: 8 * pill.s
                    height: 8 * pill.s
                    name: "bolt"
                    color: Theme.cream
                    stroke: 1.8
                }
            }
            Rectangle {
                anchors.left: cbBody.right
                anchors.verticalCenter: parent.verticalCenter
                anchors.leftMargin: 0.6 * pill.s
                width: 1.6 * pill.s
                height: 4 * pill.s
                radius: 0.8 * pill.s
                color: cb.battColor
            }
        }
        MouseArea {
            anchors.fill: parent
            cursorShape: Qt.PointingHandCursor
            onClicked: pill.setWifiCardView("battery")
        }
    }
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
        CcBatteryIcon {}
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
            onActivated: { Quickshell.execDetached(["qs", "-p", Quickshell.env("HOME") + "/.config/quickshell/dynamique-island", "ipc", "call", "dynamique-island", "settings"]); pill.setWifiCardView(""); }
        } }
    }
    Component { id: ccHPower
        Item { HeaderIconBtn { host: pill; anchors.centerIn: parent; glyph: "shutdown"; iconSize: 17; tip: "Alimentation"; onActivated: pill.setWifiCardView("power") } }
    }
    Component { id: ccHeaderC
        Item { CardHeader { host: pill; anchors.verticalCenter: parent.verticalCenter; width: parent.width } }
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
            onChevronClicked: { Quickshell.execDetached(["qs", "-p", Quickshell.env("HOME") + "/.config/quickshell/dynamique-island", "ipc", "call", "dynamique-island", "settingsPage", "ecrans"]); pill.setWifiCardView(""); }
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
    Component { id: ccMediaC
        Rectangle {
            id: mc
            /** Carte large (style Material 3) si activée et assez de place ; sinon l'ancien lecteur adaptatif. */
            readonly property bool useWide: Flags.ccMediaWide && height >= 100 * pill.s && width >= 230 * pill.s
            radius: Ui.shape(20) * pill.s
            color: useWide ? "transparent" : Ui.tileOff
            border.width: (Ui.flat || useWide) ? 0 : 1
            border.color: Ui.tileEdge
            clip: true
            Text {
                visible: !pill.hasMedia && !(mc.useWide && JellyNow.active)
                anchors.centerIn: parent
                text: "Aucun média"
                color: Theme.faint
                font.family: Theme.font
                font.pixelSize: 11 * pill.s
            }
            Item {
                anchors.fill: parent
                visible: !mc.useWide
                MediaPanel {
                    activeCard: !mc.useWide
                    panelHeight: mc.height
                    panelRadius: mc.radius
                }
            }
            MediaCardWide {
                // Un peu d'air au-dessus : la carte ne colle plus au curseur du volume.
                anchors.fill: parent
                anchors.topMargin: 6 * pill.s
                visible: mc.useWide && (pill.hasMedia || JellyNow.active)
            }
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
    Component { id: ccCalC
        Rectangle {
            id: calBlk
            readonly property date nowD: { void clock.hhmm; return new Date(); }
            readonly property string key: Holidays.keyOf(nowD)
            readonly property var evs: Events.upcoming(clock.now)
            readonly property string ferie: Holidays.ferie(key)
            readonly property var loc: Qt.locale("fr_FR")
            readonly property real tileW: 54 * pill.s
            width: parent ? parent.width : 0
            height: parent ? parent.height : 0
            radius: Ui.shape(20) * pill.s
            color: Ui.material ? Qt.alpha(Theme.cream, calMa.containsMouse ? 0.10 : 0.07)
                 : (Ui.liquid ? (calMa.containsMouse ? Ui.tileOffHover : Ui.tileOff) : Ui.slab(0.55))
            border.width: Ui.flat ? 0 : 1
            border.color: Ui.liquid ? Ui.tileEdge : Theme.frameBorder
            Behavior on color { ColorAnimation { duration: Motion.fast } }
            clip: true

            MouseArea {
                id: calMa
                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: pill.requestSurface("calendar")
            }
            // Jour : mois en petit, numéro en gros
            Rectangle {
                id: calDay
                anchors.left: parent.left; anchors.leftMargin: 14 * pill.s
                anchors.verticalCenter: parent.verticalCenter
                width: calBlk.tileW; height: Math.min(calBlk.tileW, parent.height - 20 * pill.s); radius: Ui.shape(14) * pill.s
                color: Qt.alpha(Theme.vermLit, 0.18)
                Column {
                    anchors.centerIn: parent
                    spacing: -1 * pill.s
                    Text {
                        anchors.horizontalCenter: parent.horizontalCenter
                        text: calBlk.loc.monthName(calBlk.nowD.getMonth(), Locale.ShortFormat).replace(".", "").toUpperCase()
                        color: Theme.vermLit
                        font.family: Theme.font; font.pixelSize: 9 * pill.s; font.weight: Font.Bold
                        font.letterSpacing: 0.8 * pill.s
                    }
                    Text {
                        anchors.horizontalCenter: parent.horizontalCenter
                        text: calBlk.nowD.getDate()
                        color: Theme.cream
                        font.family: Theme.font; font.pixelSize: 22 * pill.s; font.weight: Font.Bold
                        font.features: { "tnum": 1 }
                    }
                }
            }
            Component.onCompleted: Weather.needed = true
            // Météo du moment : pictogramme et température, à droite du texte
            Row {
                id: calWx
                visible: Weather.ready
                anchors.right: calChevron.left; anchors.rightMargin: 8 * pill.s
                anchors.verticalCenter: parent.verticalCenter
                spacing: 5 * pill.s
                GlyphIcon {
                    anchors.verticalCenter: parent.verticalCenter
                    width: 16 * pill.s; height: width
                    name: Weather.glyphFor(Weather.codeNow, Weather.isDay)
                    color: Theme.vermLit; stroke: 1.9
                }
                Text {
                    anchors.verticalCenter: parent.verticalCenter
                    text: Weather.tempNow + "°"
                    color: Theme.cream
                    font.family: Theme.font; font.pixelSize: 15 * pill.s; font.weight: Font.DemiBold
                    font.features: { "tnum": 1 }
                }
            }
            Column {
                anchors.left: calDay.right; anchors.leftMargin: 12 * pill.s
                anchors.right: calWx.visible ? calWx.left : calChevron.left; anchors.rightMargin: 8 * pill.s
                anchors.verticalCenter: parent.verticalCenter
                spacing: 2 * pill.s
                Text {
                    width: parent.width; elide: Text.ElideRight
                    text: "Calendrier"
                    color: Theme.cream
                    font.family: Theme.font; font.pixelSize: 11.5 * pill.s; font.weight: Font.DemiBold
                }
                Text {
                    width: parent.width; elide: Text.ElideRight
                    text: { var d = calBlk.loc.toString(calBlk.nowD, "dddd d MMMM"); return d.charAt(0).toUpperCase() + d.slice(1); }
                    color: Theme.dim
                    font.family: Theme.font; font.pixelSize: 10.5 * pill.s
                }
                Text {
                    width: parent.width; elide: Text.ElideRight
                    text: calBlk.ferie !== "" ? calBlk.ferie
                        : (calBlk.evs.length > 0 ? ((calBlk.evs[0].time ? calBlk.evs[0].time + " · " : "") + (calBlk.evs[0].text || "")
                            + (calBlk.evs.length > 1 ? "  +" + (calBlk.evs.length - 1) : ""))
                        : "Rien de prévu")
                    color: (calBlk.ferie !== "" || calBlk.evs.length > 0) ? Theme.vermLit : Theme.faint
                    font.family: Theme.font; font.pixelSize: 10.5 * pill.s; font.weight: Font.Medium
                }
            }
            GlyphIcon {
                id: calChevron
                anchors.right: parent.right; anchors.rightMargin: 12 * pill.s
                anchors.verticalCenter: parent.verticalCenter
                width: 14 * pill.s; height: width; name: "chevron-right"; stroke: 2
                color: calMa.containsMouse ? Theme.cream : Theme.subtle
            }
        }
    }

    component QuickTile: Rectangle {
        id: tile
        property string glyph: ""
        /** Logo réel (chemin résolu, ex. Quickshell.iconPath("protonvpn-logo",
         *  true)) affiché à la place du glyphe vectoriel quand non vide —
         *  pour une marque (ProtonVPN...) qu'un tracé monochrome maison ne
         *  représenterait pas correctement. */
        property string iconSource: ""
        /** Tuile Wi-Fi : au lieu du glyphe statique GlyphIcon("wifi"), le même
         *  [[WifiGlyph]] animé par niveau de signal que [[wifiBubble]] — pour
         *  que la bulle et la tuile de la carte montrent exactement le même
         *  logo, cohérent des deux côtés plutôt que deux dessins différents. */
        property bool wifiIcon: false
        property real wifiLevel: 0
        property string title: ""
        property string subtitle: ""
        property bool on: false
        /** Icône crayon optionnelle en coin haut-droit : tuiles avec un
         *  réglage annexe (horaire programmé du filtre de nuit...) plutôt que
         *  le simple on/off couvert par activated(). editing teinte le crayon
         *  pour indiquer que son panneau est déjà ouvert. */
        property bool editable: false
        property bool editing: false
        /** Icône rafraîchir optionnelle, même coin que le crayon (mutuellement
         *  exclusives en pratique — aucune tuile n'a besoin des deux) : pour
         *  un réglage où l'utilisateur veut forcer une action ponctuelle
         *  (relancer un scan Wi-Fi...) sans ouvrir la sous-page. refreshing
         *  fait tourner l'icône pendant l'opération, même langage que le
         *  bouton recharger de WifiSurface. */
        property bool refreshable: false
        property bool refreshing: false
        signal activated()
        signal altActivated()
        signal editRequested()
        signal refreshRequested()

        /** 3 colonnes : tuile compacte (icône + titre), sous-titre masqué. */
        /** Posé par le Centre de contrôle : 0 = automatique (réglage Colonnes) ; 1 = rangée (badge + titre) ;
         *  2 = compact (icône au-dessus du titre) ; 3 = icône seule. forceH > 0 impose la hauteur. */
        property int layoutMode: 0
        property real forceH: 0
        readonly property bool iconOnly: layoutMode === 3
        readonly property bool compact: layoutMode === 2 || layoutMode === 3 || (layoutMode === 0 && pill.tileCols === 3)
        height: forceH > 0 ? forceH : (compact ? 62 : 54) * pill.s
        radius: iconOnly ? Math.min(width, height) / 2 : (compact ? 20 * pill.s : height / 2)
        /** Tuile toujours neutre, active ou non : seul le rond du logo s'allume, à la couleur tirée du fond d'écran. */
        color: pill.ccV2 ? Qt.rgba(1, 1, 1, tileArea.containsMouse ? 0.10 : 0.065)
            : (tileArea.containsMouse ? Ui.tileOffHover : Ui.tileOff)
        /** Logo posé sur le rond allumé : sombre, pour rester lisible sur l'accent. */
        readonly property color v2Dark: Qt.rgba(0.04, 0.07, 0.065, 0.95)
        /** Liseré : jusque-là seul élément "carte" de toute la carte wifi
         *  sans bordure (wifiCard/mediaCard/jellyCard en ont tous une) — les
         *  tuiles paraissaient plates, presque des blocs de couleur nus
         *  plutôt que des cartes à part entière. Teinté à l'accent quand
         *  activée, même langage que [[LongSliderTile]]. */
        border.width: (Ui.flat || pill.ccV2) ? (0) : (1)
        /** Appui : la tuile s'enfonce (0,94), puis revient avec un petit
         *  rebond (OutBack) ; au survol elle se soulève ; à l'activation, `pop`
         *  lui donne un léger coup d'agrandissement. */
        property real pop: 1
        scale: (Ui.material ? (tileArea.containsMouse ? 1.02 : 1) : (tileArea.containsMouse ? 1.025 : 1))
               * (tileArea.pressed ? 0.94 : 1) * pop
        border.color: Ui.tileEdge
        clip: true

        Behavior on color { ColorAnimation { duration: Motion.fast } }
        Behavior on border.color { ColorAnimation { duration: Motion.fast } }
        Behavior on scale {
            NumberAnimation {
                duration: tileArea.pressed ? Math.round(Motion.fast * 0.6) : Motion.standard
                easing.type: tileArea.pressed ? Easing.OutQuad : Easing.OutBack
            }
        }

        onOnChanged: if (!Flags.reduceMotion) popAnim.restart()
        SequentialAnimation {
            id: popAnim
            NumberAnimation { target: tile; property: "pop"; to: 1.08; duration: Math.round(Motion.fast * 0.5); easing.type: Easing.OutQuad }
            NumberAnimation { target: tile; property: "pop"; to: 1; duration: Motion.standard; easing.type: Easing.OutBack }
        }

        /** Éclair de clic : voile clair qui s'efface sur toute la tuile. */
        Rectangle {
            id: clickFlash
            anchors.fill: parent
            radius: tile.radius
            color: Theme.cream
            opacity: 0
            NumberAnimation on opacity {
                id: flashAnim
                running: false
                from: 0.24
                to: 0
                duration: Motion.standard
                easing.type: Easing.OutQuad
            }
        }

        /** Même liseré haut façon verre que [[LongSliderTile]] : sans lui la
         *  tuile jurait, seule surface de la carte à ne pas porter ce reflet
         *  déjà sur wifiCard/mediaCard/jellyCard et le fader du dessous. */
        Rectangle {
            anchors.top: parent.top
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.topMargin: 1
            anchors.leftMargin: 14 * pill.s
            anchors.rightMargin: 14 * pill.s
            height: 1
            color: Ui.flat ? ("transparent") : (Theme.sheen)
        }

        // Compact (3 colonnes) : icône centrée au-dessus du titre.
        Column {
            visible: tile.compact
            anchors.centerIn: parent
            spacing: 5 * pill.s
            Item {
                anchors.horizontalCenter: parent.horizontalCenter
                width: 18 * pill.s
                height: 18 * pill.s
                GlyphIcon {
                    anchors.fill: parent
                    visible: tile.iconSource.length === 0 && !(tile.wifiIcon && tile.on)
                    name: tile.wifiIcon ? "wifi-off" : tile.glyph
                    color: Ui.material ? (tile.on ? Theme.vermLit : Theme.subtle) : (tile.on ? Theme.vermLit : Theme.faint)
                    stroke: 1.9
                }
                WifiGlyph {
                    anchors.centerIn: parent
                    visible: tile.wifiIcon && tile.on
                    s: pill.s
                    level: tile.wifiLevel
                    on: tile.on
                    stroke: 1.9
                }
                Image {
                    anchors.fill: parent
                    visible: tile.iconSource.length > 0
                    source: tile.iconSource
                    sourceSize.width: 36
                    sourceSize.height: 36
                }
            }
            Text {
                visible: !tile.iconOnly
                anchors.horizontalCenter: parent.horizontalCenter
                width: tile.width - 12 * pill.s
                horizontalAlignment: Text.AlignHCenter
                elide: Text.ElideRight
                text: tile.title
                color: tile.on ? Theme.cream : (Ui.liquid ? Ui.label2 : Theme.subtle)
                font.family: Theme.font
                font.pixelSize: 10 * pill.s
                font.weight: Font.DemiBold
            }
        }

        Row {
            visible: !tile.compact
            anchors.left: parent.left
            anchors.verticalCenter: parent.verticalCenter
            anchors.leftMargin: 10 * pill.s
            spacing: 8 * pill.s

            Rectangle {
                anchors.verticalCenter: parent.verticalCenter
                width: 30 * pill.s
                height: 30 * pill.s
                radius: width / 2
                /** Badge teinté à l'accent quand actif (même léger halo que le
                 *  fond de la tuile), au lieu de rester neutre alors que tout
                 *  autour d'elle s'allume — c'était la seule incohérence entre
                 *  QuickTile et [[LongSliderTile]] (badge déjà bordé accent). */
                color: tile.on ? Theme.vermLit : (pill.ccV2 ? Qt.rgba(1, 1, 1, 0.10) : (Ui.material ? Qt.alpha(Theme.cream, 0.10) : Theme.frameBg))
                border.width: (Ui.flat || pill.ccV2) ? (0) : (1)
                border.color: tile.on ? Theme.vermLit : Theme.frameBorder

                Behavior on color { ColorAnimation { duration: Motion.fast } }
                Behavior on border.color { ColorAnimation { duration: Motion.fast } }

                GlyphIcon {
                    anchors.centerIn: parent
                    visible: tile.iconSource.length === 0 && !(tile.wifiIcon && tile.on)
                    width: 16 * pill.s
                    height: 16 * pill.s
                    name: tile.wifiIcon ? "wifi-off" : tile.glyph
                    color: tile.on ? tile.v2Dark : (pill.ccV2 ? Theme.cream : (Ui.material ? Theme.subtle : Theme.faint))
                    stroke: 1.9
                }

                WifiGlyph {
                    anchors.centerIn: parent
                    visible: tile.wifiIcon && tile.on
                    s: pill.s
                    level: tile.wifiLevel
                    on: tile.on
                    litColor: tile.on ? tile.v2Dark : Theme.vermLit
                    stroke: 1.9
                }

                Image {
                    anchors.centerIn: parent
                    visible: tile.iconSource.length > 0
                    width: 17 * pill.s
                    height: 17 * pill.s
                    source: tile.iconSource
                    sourceSize.width: 34
                    sourceSize.height: 34
                    fillMode: Image.PreserveAspectFit
                    smooth: true
                    asynchronous: true
                    opacity: tile.on ? 1 : 0.55
                }
            }

            Column {
                anchors.verticalCenter: parent.verticalCenter
                spacing: 2 * pill.s

                Text {
                    visible: text.length > 0
                    text: tile.title
                    color: Theme.cream
                    font.family: Theme.font
                    font.pixelSize: 11.5 * pill.s
                    font.weight: Font.DemiBold
                    elide: Text.ElideRight
                    // Jamais d'abréviation (« Ne pas dér… ») : le texte rétrécit un peu pour tenir en entier.
                    fontSizeMode: Text.HorizontalFit
                    minimumPixelSize: 8.5 * pill.s
                    width: Math.max(40 * pill.s, tile.width - ((tile.editable || tile.refreshable) ? 80 : 58) * pill.s)
                }
                Text {
                    visible: text.length > 0
                    text: tile.subtitle
                    color: Ui.liquid ? Ui.label2 : Theme.subtle
                    font.family: Theme.font
                    font.pixelSize: 9.5 * pill.s
                    elide: Text.ElideRight
                    width: Math.max(40 * pill.s, tile.width - ((tile.editable || tile.refreshable) ? 80 : 58) * pill.s)
                }
            }
        }

        MouseArea {
            id: tileArea
            anchors.fill: parent
            hoverEnabled: true
            acceptedButtons: Qt.LeftButton | Qt.RightButton
            cursorShape: Qt.PointingHandCursor
            onPressed: if (!Flags.reduceMotion) flashAnim.restart()
            onClicked: (e) => {
                if (e.button === Qt.RightButton) {
                    tile.altActivated();
                    return;
                }
                tile.activated();
            }
        }

        /** Déclaré après tileArea : reçoit le clic en priorité sur sa petite
         *  zone, tileArea garde le reste de la tuile pour activated(). */
        Item {
            id: editBtn
            visible: tile.editable
            anchors.right: parent.right
            anchors.verticalCenter: parent.verticalCenter
            anchors.rightMargin: 8 * pill.s
            width: 24 * pill.s
            height: 24 * pill.s

            GlyphIcon {
                anchors.centerIn: parent
                width: 14 * pill.s
                height: 14 * pill.s
                name: "pencil"
                color: tile.editing ? Theme.vermLit : (editArea.containsMouse ? Theme.cream : Theme.iconDim)
                stroke: 1.8
            }

            MouseArea {
                id: editArea
                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: tile.editRequested()
            }
        }

        /** Même emplacement que editBtn, pour une tuile refreshable plutôt
         *  qu'editable (jamais les deux ensemble). */
        Item {
            id: refreshBtn
            visible: tile.refreshable
            anchors.right: parent.right
            anchors.verticalCenter: parent.verticalCenter
            anchors.rightMargin: 8 * pill.s
            width: 24 * pill.s
            height: 24 * pill.s

            GlyphIcon {
                id: refreshGlyph
                anchors.centerIn: parent
                width: 14 * pill.s
                height: 14 * pill.s
                name: "reboot"
                color: tile.refreshing ? Theme.flameGlow : (refreshArea.containsMouse ? Theme.cream : Theme.iconDim)
                stroke: 1.8

                RotationAnimator {
                    target: refreshGlyph
                    running: tile.refreshing
                    from: 0
                    to: 360
                    duration: Motion.ms(1000)
                    loops: Animation.Infinite
                    onRunningChanged: if (!running) refreshGlyph.rotation = 0
                }
            }

            MouseArea {
                id: refreshArea
                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: tile.refreshRequested()
            }
        }
    }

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
     * Bouton-icône tonal (Material 3 "standard icon button") pour la rangée
     * d'icônes rapides de wifiCard (moniteur, réglages, alimentation) : avant,
     * un simple glyphe qui changeait juste de couleur au survol, sans le
     * disque tonal que portent déjà les badges de [[QuickTile]] — la carte
     * paraissait à moitié habillée. Le disque ne se révèle qu'au survol
     * (transparent au repos) : ce sont des actions ponctuelles, pas des
     * bascules on/off comme les tuiles, donc pas de fond permanent à
     * afficher.
     */
    /**
     * Rangée d'icônes rapides, en haut à droite : batterie, ne pas
     * déranger, réglages, alimentation — de simples boutons-icônes
     * plutôt que des tuiles, même logique que les raccourcis de coin
     * d'un centre de contrôle.
     */
    /** Notifications : aperçu des dernières notifications groupées par
     *  application, même source ([[Notifs]].groups) que [[Link]] qui
     *  affiche l'historique complet ; clic sur la tuile ouvre ce même
     *  historique, "Tout effacer" reste local (ne propage pas au clic
     *  de la tuile grâce à l'ordre d'empilement). */
    /**
     * Média : pochette plein cadre en fond (floutée façon verre, glisse en
     * fondu au changement de morceau), titre en gras / artiste / album
     * (coupés par « … »), barre de progression en onde cliquable (seek) avec
     * temps écoulé / durée, précédent / lecture / suivant (précédent et
     * suivant seulement avec une playlist). Couleurs tirées de la pochette
     * (pill.mediaAccent). Changer de lecteur : molette sur la pastille.
     * Cliquer la pochette/le titre relève la fenêtre du lecteur (mp.raise()).
     *
     * Composant partagé plutôt que dupliqué : instancié en compact dans la
     * carte wifi ET en grand format dans sa propre bulle/carte à gauche du
     * pill (voir mediaBubble/mediaCard plus bas) — `panelHeight` ajuste la
     * taille de la pochette selon l'usage, `activeCard` indique si SA carte
     * hôte est bien ouverte (coupe le flou GPU sinon, même si l'autre carte,
     * elle, est ouverte).
     */
    /** Carte média « large » façon Material 3 : fond teinté par la pochette, pochette carrée arrondie, titre / artiste /
     *  temps, précédent · barre ondulée · suivant, et un gros bouton lecture-pause rond à droite. Utilisée par le contrôle
     *  « Lecteur média » du centre de contrôle (Flags.ccMediaWide). */
    component MediaCardWide: Rectangle {
        id: wide
        readonly property var mp: Players.active
        /** Aucun lecteur MPRIS : la lecture Jellyfin vue par le serveur (affichage seul, sans commandes). */
        readonly property bool jelly: !pill.hasMedia && JellyNow.active
        readonly property real pos: jelly ? JellyNow.livePos : Players.livePos
        readonly property real len: jelly ? JellyNow.len : Players.lengthSec
        readonly property bool isPlaying: jelly ? !JellyNow.paused : Players.playing
        /** Spotify : pochette en étiquette d'un vinyle qui tourne (comme la carte de la bulle média). */
        readonly property bool vinyl: !jelly && Players.brand === "spotify" && wArtImg.status === Image.Ready
        readonly property bool hasPlaylist: mp && (mp.canGoNext || mp.canGoPrevious)
        readonly property real pad: Math.max(10, Math.min(16, height * 0.1)) * pill.s
        /** Pochette : au plus le tiers de la largeur (carte étroite = texte lisible) ; le bloc est centré à la verticale. */
        readonly property real artSize: Math.max(40 * pill.s, Math.min(height - 2 * pad, width * 0.26))
        readonly property real vpad: (height - artSize) / 2
        readonly property real frac: wide.len > 0 ? Math.max(0, Math.min(1, wide.pos / wide.len)) : 0
        readonly property bool seekable: !jelly && wide.len > 0 && mp && mp.canSeek
        readonly property color tint: pill.mediaTint
        radius: Ui.shape(22) * pill.s
        clip: true
        border.width: Ui.liquid ? 1 : 0
        border.color: Ui.tileEdge
        gradient: Gradient {
            orientation: Gradient.Horizontal
            // Même teinte neutre que la piste des curseurs (crème à 14 %), avec un soupçon d'accent.
            GradientStop { position: 0.0; color: Qt.tint(Qt.alpha(Theme.cream, 0.14), Qt.alpha(wide.tint, 0.05)) }
            GradientStop { position: 1.0; color: Qt.tint(Qt.alpha(Theme.cream, 0.14), Qt.alpha(wide.tint, 0.13)) }
        }

        /** Compteur qui force le recalcul de l'heure de fin (en pause, la position ne bouge plus mais l'heure, si). */
        property int tick: 0
        Timer { interval: 30000; running: wide.visible; repeat: true; onTriggered: wide.tick++ }
        /** « Reste 19 min · fin 03:12 » : minutes restantes et heure d'arrivée si la lecture continue maintenant. */
        property bool remainMinutes: true
        function remainText(rem) {
            var m = Math.max(0, Math.ceil(rem / 60));
            var e = new Date(Date.now() + Math.max(0, rem) * 1000);
            var end = "fin " + ("0" + e.getHours()).slice(-2) + ":" + ("0" + e.getMinutes()).slice(-2);
            return wide.remainMinutes ? "Reste " + m + " min · " + end : end;
        }

        function fmt(sec) {
            var s = Math.max(0, Math.round(sec)), h = Math.floor(s / 3600), m = Math.floor((s % 3600) / 60), r = s % 60;
            return h > 0 ? h + ":" + (m < 10 ? "0" + m : m) + ":" + (r < 10 ? "0" + r : r) : m + ":" + (r < 10 ? "0" + r : r);
        }

        // Clic sur la carte : relève la fenêtre du lecteur (sous les boutons grâce à l'ordre de déclaration).
        MouseArea {
            anchors.fill: parent
            enabled: wide.mp && wide.mp.canRaise
            cursorShape: Qt.PointingHandCursor
            onClicked: wide.mp.raise()
        }

        // Pochette carrée arrondie
        Item {
            id: wArt
            x: wide.pad
            y: wide.vpad
            width: wide.artSize
            height: wide.artSize
            Image {
                id: wArtImg
                anchors.fill: parent
                source: (wide.jelly ? JellyNow.art : Players.artUrl)
                fillMode: Image.PreserveAspectCrop
                asynchronous: true
                sourceSize: Qt.size(Math.ceil(width * 1.5), Math.ceil(height * 1.5))
                visible: false
            }
            Item {
                id: wArtMask
                anchors.fill: parent
                layer.enabled: true
                visible: false
                Rectangle { anchors.fill: parent; radius: Ui.shape(16) * pill.s; color: "black" }
            }
            MultiEffect {
                anchors.fill: parent
                source: wArtImg
                visible: wArtImg.status === Image.Ready && !wide.vinyl
                maskEnabled: true
                maskSource: wArtMask
                maskThresholdMin: 0.5
                maskSpreadAtMin: 1.0
            }
            // Sans pochette : l'icône de l'appli sur une pastille teintée
            Rectangle {
                anchors.fill: parent
                visible: wArtImg.status !== Image.Ready && !wide.vinyl
                radius: Ui.shape(16) * pill.s
                color: Qt.alpha(wide.tint, 0.25)
                Image {
                    anchors.centerIn: parent
                    width: parent.width * 0.5
                    height: width
                    source: Players.appIconFor(Players.active)
                    fillMode: Image.PreserveAspectFit
                    asynchronous: true
                }
            }
            // Vinyle (Spotify) : sillons, pochette ronde en étiquette, tourne en lecture, reflet fixe.
            Item {
                id: wVinyl
                anchors.fill: parent
                visible: wide.vinyl
                Item {
                    id: wDisc
                    anchors.fill: parent
                    Canvas {
                        anchors.fill: parent
                        onWidthChanged: requestPaint()
                        onPaint: {
                            var ctx = getContext("2d"), c = width / 2;
                            ctx.reset();
                            ctx.fillStyle = "#0d0d0f";
                            ctx.beginPath(); ctx.arc(c, c, c, 0, 2 * Math.PI); ctx.fill();
                            for (var r = c * 0.98; r > c * 0.42; r -= 1.6) {
                                ctx.strokeStyle = (Math.round(r) % 2) ? "rgba(255,255,255,0.045)" : "rgba(0,0,0,0.35)";
                                ctx.lineWidth = 0.8;
                                ctx.beginPath(); ctx.arc(c, c, r, 0, 2 * Math.PI); ctx.stroke();
                            }
                            ctx.strokeStyle = "rgba(255,255,255,0.10)";
                            ctx.lineWidth = 1.2;
                            ctx.beginPath(); ctx.arc(c, c, c - 0.8, 0, 2 * Math.PI); ctx.stroke();
                        }
                    }
                    Image {
                        id: wLabelImg
                        anchors.centerIn: parent
                        width: parent.width * 0.42
                        height: width
                        source: wide.vinyl ? Players.artUrl : ""
                        fillMode: Image.PreserveAspectCrop
                        asynchronous: true
                        sourceSize: Qt.size(160, 160)
                        visible: false
                    }
                    Item {
                        id: wLabelMask
                        anchors.fill: wLabelImg
                        layer.enabled: true
                        visible: false
                        Rectangle { anchors.fill: parent; radius: width / 2; color: "black" }
                    }
                    MultiEffect {
                        anchors.fill: wLabelImg
                        source: wLabelImg
                        maskEnabled: true
                        maskSource: wLabelMask
                        maskThresholdMin: 0.5
                        maskSpreadAtMin: 1.0
                    }
                    Rectangle {
                        anchors.centerIn: parent
                        width: parent.width * 0.44
                        height: width
                        radius: width / 2
                        color: "transparent"
                        border.width: 1
                        border.color: Qt.alpha(wide.tint, 0.55)
                    }
                    Rectangle {
                        anchors.centerIn: parent
                        width: 6 * pill.s
                        height: width
                        radius: width / 2
                        color: "#0d0d0f"
                        border.width: 1
                        border.color: Qt.alpha("white", 0.25)
                    }
                    RotationAnimation on rotation {
                        running: wide.vinyl && wide.visible
                        paused: running && !wide.isPlaying
                        from: 0
                        to: 360
                        duration: Motion.ms(4000)
                        loops: Animation.Infinite
                    }
                }
                Canvas {
                    anchors.fill: parent
                    onWidthChanged: requestPaint()
                    onPaint: {
                        var ctx = getContext("2d"), c = width / 2;
                        ctx.reset();
                        var g = ctx.createLinearGradient(0, 0, width, height);
                        g.addColorStop(0.0, "rgba(255,255,255,0.16)");
                        g.addColorStop(0.35, "rgba(255,255,255,0.0)");
                        g.addColorStop(0.65, "rgba(255,255,255,0.0)");
                        g.addColorStop(1.0, "rgba(255,255,255,0.07)");
                        ctx.fillStyle = g;
                        ctx.beginPath(); ctx.arc(c, c, c, 0, 2 * Math.PI); ctx.fill();
                    }
                }
            }
        }

        // Bouton lecture / pause, rond, à droite
        Rectangle {
            id: wPlay
            readonly property real d: Math.max(36 * pill.s, Math.min(58 * pill.s, Math.min(wide.height * 0.36, wide.width * 0.14)))
            anchors.right: parent.right
            anchors.rightMargin: wide.pad
            anchors.verticalCenter: parent.verticalCenter
            width: d
            height: d
            radius: d / 2
            color: Qt.alpha(Theme.cream, wPlayArea.containsMouse ? 0.26 : 0.18)
            scale: wPlayArea.pressed ? 0.92 : 1
            Behavior on color { ColorAnimation { duration: Motion.fast } }
            Behavior on scale { NumberAnimation { duration: Math.round(90 * Motion.mult) } }
            GlyphIcon {
                anchors.centerIn: parent
                width: parent.d * 0.42
                height: width
                name: wide.isPlaying ? "pause" : "play"
                color: Theme.cream
            }
            MouseArea {
                id: wPlayArea
                anchors.fill: parent
                hoverEnabled: true
                enabled: wide.jelly || (wide.mp && wide.mp.canTogglePlaying)
                cursorShape: Qt.PointingHandCursor
                onClicked: { if (wide.jelly) JellyNow.toggle(); else wide.mp.togglePlaying(); }
            }
        }

        // Titre, artiste, temps
        Column {
            id: wText
            anchors.left: wArt.right
            anchors.leftMargin: 10 * pill.s
            anchors.right: wPlay.left
            anchors.rightMargin: 6 * pill.s
            anchors.top: parent.top
            anchors.topMargin: wide.vpad
            spacing: 2 * pill.s
            Text {
                width: parent.width
                text: (wide.jelly ? JellyNow.title : Players.shownTitle)
                elide: Text.ElideRight
                color: Theme.cream
                font.family: Theme.font
                font.pixelSize: Math.max(12, Math.min(16, wide.height * 0.1)) * pill.s
                font.weight: Font.DemiBold
            }
            Text {
                width: parent.width
                visible: text.length > 0
                text: (wide.jelly ? JellyNow.sub : Players.artist)
                elide: Text.ElideRight
                color: Ui.liquid ? Ui.label2 : Qt.alpha(Theme.cream, 0.68)
                font.family: Theme.font
                font.pixelSize: Math.max(10, Math.min(14, wide.height * 0.085)) * pill.s
            }
            Text {
                width: parent.width
                visible: wide.len > 0 && wide.height >= 130 * pill.s
                text: wide.fmt(wide.pos) + " / " + wide.fmt(wide.len)
                color: Ui.liquid ? Ui.label3 : Qt.alpha(Theme.cream, 0.55)
                font.family: Theme.font
                font.pixelSize: Math.max(9, Math.min(13, wide.height * 0.078)) * pill.s
                font.features: { "tnum": 1 }
            }
            Text {
                width: parent.width
                visible: wide.len > 0 && wide.height >= 80 * pill.s
                text: { wide.tick; return wide.remainText(wide.len - wide.pos); }
                elide: Text.ElideRight
                color: Ui.liquid ? Ui.label3 : Qt.alpha(Theme.cream, 0.55)
                font.family: Theme.font
                font.pixelSize: Math.max(9, Math.min(11, wide.height * 0.068)) * pill.s
                font.features: { "tnum": 1 }
            }
        }

        // Précédent · barre ondulée · suivant
        Item {
            id: wCtl
            anchors.left: wText.left
            anchors.right: wText.right
            anchors.bottom: parent.bottom
            anchors.bottomMargin: wide.vpad
            height: 26 * pill.s

            Item {
                id: wPrev
                visible: wide.hasPlaylist
                anchors.left: parent.left
                anchors.verticalCenter: parent.verticalCenter
                width: 18 * pill.s
                height: 18 * pill.s
                scale: wPrevArea.pressed ? 0.8 : 1
                Behavior on scale { NumberAnimation { duration: Math.round(90 * Motion.mult) } }
                GlyphIcon { anchors.fill: parent; name: "prev"; color: wPrevArea.enabled ? Theme.cream : Qt.alpha(Theme.cream, 0.35) }
                MouseArea {
                    id: wPrevArea
                    anchors.fill: parent
                    anchors.margins: -6 * pill.s
                    enabled: wide.jelly || (wide.hasPlaylist && wide.mp && wide.mp.canGoPrevious)
                    cursorShape: Qt.PointingHandCursor
                    onClicked: { if (wide.jelly) JellyNow.prev(); else wide.mp.previous(); }
                }
            }
            Item {
                id: wNext
                visible: wide.hasPlaylist
                anchors.right: parent.right
                anchors.verticalCenter: parent.verticalCenter
                width: 18 * pill.s
                height: 18 * pill.s
                scale: wNextArea.pressed ? 0.8 : 1
                Behavior on scale { NumberAnimation { duration: Math.round(90 * Motion.mult) } }
                GlyphIcon { anchors.fill: parent; name: "next"; color: wNextArea.enabled ? Theme.cream : Qt.alpha(Theme.cream, 0.35) }
                MouseArea {
                    id: wNextArea
                    anchors.fill: parent
                    anchors.margins: -6 * pill.s
                    enabled: wide.jelly || (wide.hasPlaylist && wide.mp && wide.mp.canGoNext)
                    cursorShape: Qt.PointingHandCursor
                    onClicked: { if (wide.jelly) JellyNow.next(); else wide.mp.next(); }
                }
            }

            // Barre : partie lue en onde (s'aplatit en pause), reste en trait droit discret.
            Item {
                id: wSeek
                anchors.left: wPrev.visible ? wPrev.right : parent.left
                anchors.leftMargin: wPrev.visible ? 10 * pill.s : 0
                anchors.right: wNext.visible ? wNext.left : parent.right
                anchors.rightMargin: wNext.visible ? 10 * pill.s : 0
                anchors.verticalCenter: parent.verticalCenter
                height: parent.height
                Canvas {
                    id: wWave
                    anchors.fill: parent
                    property real phase: 0
                    property real amp: wide.isPlaying ? 2.0 * pill.s : 0
                    readonly property real frac: wide.frac
                    readonly property color accent: wide.tint
                    Behavior on amp { NumberAnimation { duration: Motion.morph; easing.type: Easing.OutCubic } }
                    NumberAnimation on phase {
                        running: wide.isPlaying && wide.visible
                        from: 0
                        to: 2 * Math.PI
                        duration: Motion.ms(1800)
                        loops: Animation.Infinite
                    }
                    onPhaseChanged: requestPaint()
                    onAmpChanged: requestPaint()
                    onFracChanged: requestPaint()
                    onAccentChanged: requestPaint()
                    onWidthChanged: requestPaint()
                    onPaint: {
                        // Même dessin que la timeline Material de mpv (uosc) : piste en pilule, partie lue en ruban ondulé aux bouts ronds (plat en pause), espace, puis poignée verticale.
                        var ctx = getContext("2d");
                        ctx.reset();
                        var mid = height / 2, th = 7 * pill.s, hw = 4 * pill.s, hh = Math.min(height * 0.62, 26 * pill.s), gap = 3 * pill.s;
                        var hx = hw / 2 + (width - hw) * frac, xe = hx - hw / 2 - gap;
                        ctx.lineCap = "round";
                        // reste de la piste : pilule discrète, après la poignée
                        var xs = hx + hw / 2 + gap;
                        if (width - xs > th) {
                            ctx.strokeStyle = Qt.alpha(Theme.cream, 0.26);
                            ctx.lineWidth = th;
                            ctx.beginPath();
                            ctx.moveTo(xs + th / 2, mid);
                            ctx.lineTo(width - th / 2, mid);
                            ctx.stroke();
                        }
                        // partie lue : ruban ondulé (onde douce comme l'anneau de batterie en charge : 1,8 s par cycle), ou pilule droite en pause
                        if (xe > th) {
                            ctx.strokeStyle = accent;
                            ctx.lineWidth = th;
                            ctx.beginPath();
                            var k = 2 * Math.PI / (32 * pill.s);
                            ctx.moveTo(th / 2, mid + amp * Math.sin(th / 2 * k - phase));
                            for (var x = th / 2 + 2; x < xe - th / 2; x += 2)
                                ctx.lineTo(x, mid + amp * Math.sin(x * k - phase));
                            ctx.lineTo(xe - th / 2, mid + amp * Math.sin((xe - th / 2) * k - phase));
                            ctx.stroke();
                        }
                        // poignée verticale
                        ctx.fillStyle = accent;
                        var rr = hw / 2, hy = mid - hh / 2;
                        ctx.beginPath();
                        ctx.moveTo(hx - hw / 2 + rr, hy);
                        ctx.arcTo(hx + hw / 2, hy, hx + hw / 2, hy + hh, rr);
                        ctx.arcTo(hx + hw / 2, hy + hh, hx - hw / 2, hy + hh, rr);
                        ctx.arcTo(hx - hw / 2, hy + hh, hx - hw / 2, hy, rr);
                        ctx.arcTo(hx - hw / 2, hy, hx + hw / 2, hy, rr);
                        ctx.closePath();
                        ctx.fill();
                    }
                }
                MouseArea {
                    anchors.fill: parent
                    anchors.topMargin: -6 * pill.s
                    anchors.bottomMargin: -6 * pill.s
                    enabled: wide.seekable
                    cursorShape: Qt.PointingHandCursor
                    onClicked: (mouse) => Players.seekTo(mouse.x / width)
                }
            }
        }
    }

    component MediaPanel: Rectangle {
        id: panel
        property real panelHeight: 130 * pill.s
        property real panelRadius: 32 * pill.s
        property bool activeCard: true
        /** Tourne-disque (Spotify avec pochette) : seulement dans la grande
         *  carte média, pas dans la version compacte de la carte wifi. */
        property bool showVinyl: false
        readonly property bool vinylOn: showVinyl && pill.hasMedia && Players.brand === "spotify" && vinylArt.status === Image.Ready
        readonly property var mp: Players.active
        /** Prev/next n'a de sens que pour une source à playlist (Spotify) ;
         *  sur une vidéo/film seule (mpv, Jellyfin, un onglet YouTube) ±10s
         *  est bien plus utile — les deux boutons changent de rôle selon ce
         *  que le lecteur expose vraiment. */
        readonly property bool hasPlaylist: mp && (mp.canGoNext || mp.canGoPrevious)
        /** Présentation selon la place (centre de contrôle redimensionnable) : bande basse (pochette, titre,
         *  boutons), petit carré (lecture seule), sinon la carte complète. Les seuils restent sous la taille de
         *  la carte média habituelle, qui garde donc sa présentation complète. */
        readonly property bool compactMode: height > 0 && height < 100 * pill.s
        readonly property bool miniMode: compactMode && width < 170 * pill.s


        /** « fin 03:12 » : heure d'arrivée si la lecture continue maintenant (la bulle n'affiche plus les minutes restantes). */
        function fmtEnd(sec) {
            var m = Math.max(0, Math.ceil(sec / 60));
            var e = new Date(Date.now() + Math.max(0, sec) * 1000);
            return "fin " + ("0" + e.getHours()).slice(-2) + ":" + ("0" + e.getMinutes()).slice(-2);
        }

        function fmtTime(sec) {
            var s = Math.max(0, Math.round(sec));
            var h = Math.floor(s / 3600);
            var m = Math.floor((s % 3600) / 60);
            var r = s % 60;
            // À partir d'une heure : h:mm:ss (pas 95:20) ; en dessous : m:ss.
            return h > 0 ? h + ":" + (m < 10 ? "0" + m : m) + ":" + (r < 10 ? "0" + r : r) : m + ":" + (r < 10 ? "0" + r : r);
        }

        width: parent.width
        visible: opacity > 0.01
        opacity: pill.hasMedia ? 1 : 0
        height: pill.hasMedia ? panel.panelHeight : 0
        radius: panel.panelRadius
        clip: true
        color: Theme.tileBg
        Behavior on opacity { NumberAnimation { duration: Motion.fast } }
        Behavior on height { NumberAnimation { duration: Motion.fast; easing.type: Motion.easeStandard } }

        /** Pochette floutée en fond. Changement de morceau : l'ancienne
         *  glisse vers la gauche en s'effaçant, la nouvelle apparaît en
         *  fondu. Flou façon verre sur le calque commun ; coupé quand la
         *  carte hôte est repliée (pas de FBO GPU pour rien). */
        property string shownArt: ""
        Item {
            id: panelArtLayer
            anchors.fill: parent
            layer.enabled: pill.hasMedia && panel.activeCard
            layer.effect: MultiEffect {
                blurEnabled: true
                blur: 0.5
                blurMax: 32
            }
            Image {
                id: panelArtPrev
                width: parent.width
                height: parent.height
                opacity: 0
                visible: opacity > 0.01
                fillMode: Image.PreserveAspectCrop
                asynchronous: true
                sourceSize: Qt.size(Math.ceil(width * 1.5), Math.ceil(height * 1.5))
            }
            Image {
                id: panelArt
                anchors.fill: parent
                source: Players.artUrl
                visible: pill.hasMedia && status === Image.Ready
                fillMode: Image.PreserveAspectCrop
                asynchronous: true
                sourceSize: Qt.size(Math.ceil(width * 1.5), Math.ceil(height * 1.5))
            }
        }
        ParallelAnimation {
            id: artSwap
            NumberAnimation { target: panelArtPrev; property: "opacity"; from: 1; to: 0; duration: Motion.morph; easing.type: Easing.OutCubic }
            NumberAnimation { target: panelArtPrev; property: "x"; from: 0; to: -panel.width * 0.25; duration: Motion.morph; easing.type: Easing.OutCubic }
            NumberAnimation { target: panelArt; property: "opacity"; from: 0; to: 1; duration: Motion.morph; easing.type: Easing.OutCubic }
        }
        Connections {
            target: Players
            function onArtUrlChanged() {
                if (panel.shownArt.length && panel.shownArt !== Players.artUrl && panel.activeCard) {
                    panelArtPrev.source = panel.shownArt;
                    artSwap.restart();
                }
                panel.shownArt = Players.artUrl;
            }
            function onTitleChanged() { if (panel.activeCard) headerSwap.restart(); }
        }
        Component.onCompleted: shownArt = Players.artUrl
        /** Repli quand le lecteur ne fournit pas de pochette (mpv sur un
         *  fichier local, par ex. : mpv-mpris ne remonte pas de art) :
         *  l'icône de l'appli plutôt qu'un rectangle vide. */
        Image {
            anchors.centerIn: parent
            width: parent.width * 0.35
            height: width
            source: Players.appIconFor(Players.active)
            fillMode: Image.PreserveAspectFit
            asynchronous: true
            smooth: true
            visible: pill.hasMedia && panelArt.status !== Image.Ready && status === Image.Ready
        }
        Rectangle {
            anchors.fill: parent
            color: "black"
            opacity: pill.hasMedia ? 0.3 : 0
        }

        /** Clic sur la zone titre/pochette : relève la fenêtre du lecteur.
         *  Sous les boutons/badge/sélecteur (qui ont leurs propres
         *  MouseArea) grâce à l'ordre de déclaration. */
        MouseArea {
            anchors.fill: parent
            enabled: pill.hasMedia && panel.mp && panel.mp.canRaise
            cursorShape: Qt.PointingHandCursor
            onClicked: panel.mp.raise()
        }

        /**
         * Tourne-disque (Spotify) : vinyle noir à sillons, pochette en
         * étiquette au centre ; tourne pendant la lecture (33 tours ≈ 1,8 s
         * par tour, ralenti ici à 4 s pour rester doux), s'arrête en pause
         * sans revenir à zéro. Reflet fixe par-dessus (il ne tourne pas, comme
         * sur un vrai disque) et bras de lecture qui se pose / se relève.
         */
        Item {
            id: turntable
            visible: panel.vinylOn
            opacity: panel.vinylOn ? 1 : 0
            Behavior on opacity { NumberAnimation { duration: Motion.standard } }
            width: 104 * pill.s
            height: width
            anchors.right: parent.right
            anchors.top: parent.top
            anchors.rightMargin: 14 * pill.s
            anchors.topMargin: 12 * pill.s

            // Ombre portée du disque
            Rectangle {
                anchors.centerIn: parent
                anchors.verticalCenterOffset: 3 * pill.s
                width: parent.width
                height: width
                radius: width / 2
                color: Qt.alpha("black", 0.45)
                layer.enabled: panel.vinylOn
                layer.effect: MultiEffect { blurEnabled: true; blur: 0.6; blurMax: 16 }
            }

            Item {
                id: disc
                anchors.fill: parent
                // Vinyle : noir profond + sillons (cercles fins alternés)
                Canvas {
                    anchors.fill: parent
                    onWidthChanged: requestPaint()
                    onPaint: {
                        var ctx = getContext("2d"), c = width / 2;
                        ctx.reset();
                        ctx.fillStyle = "#0d0d0f";
                        ctx.beginPath(); ctx.arc(c, c, c, 0, 2 * Math.PI); ctx.fill();
                        for (var r = c * 0.98; r > c * 0.42; r -= 1.6) {
                            ctx.strokeStyle = (Math.round(r) % 2) ? "rgba(255,255,255,0.045)" : "rgba(0,0,0,0.35)";
                            ctx.lineWidth = 0.8;
                            ctx.beginPath(); ctx.arc(c, c, r, 0, 2 * Math.PI); ctx.stroke();
                        }
                        // bord biseauté
                        ctx.strokeStyle = "rgba(255,255,255,0.10)";
                        ctx.lineWidth = 1.2;
                        ctx.beginPath(); ctx.arc(c, c, c - 0.8, 0, 2 * Math.PI); ctx.stroke();
                    }
                }
                // Étiquette = pochette en rond
                Image {
                    id: vinylArt
                    anchors.centerIn: parent
                    width: parent.width * 0.40
                    height: width
                    source: panel.showVinyl ? Players.artUrl : ""
                    fillMode: Image.PreserveAspectCrop
                    asynchronous: true
                    sourceSize: Qt.size(160, 160)
                    visible: false
                }
                Item {
                    id: vinylMask
                    anchors.fill: vinylArt
                    layer.enabled: true
                    visible: false
                    Rectangle { anchors.fill: parent; radius: width / 2; color: "black" }
                }
                MultiEffect {
                    anchors.fill: vinylArt
                    source: vinylArt
                    maskEnabled: true
                    maskSource: vinylMask
                    maskThresholdMin: 0.5
                    maskSpreadAtMin: 1.0
                }
                // Anneau autour de l'étiquette + trou central
                Rectangle {
                    anchors.centerIn: parent
                    width: parent.width * 0.42
                    height: width
                    radius: width / 2
                    color: "transparent"
                    border.width: 1
                    border.color: Qt.alpha(pill.mediaTint, 0.55)
                }
                Rectangle {
                    anchors.centerIn: parent
                    width: 6 * pill.s
                    height: width
                    radius: width / 2
                    color: "#0d0d0f"
                    border.width: 1
                    border.color: Qt.alpha("white", 0.25)
                }
                RotationAnimation on rotation {
                    running: panel.vinylOn && panel.activeCard
                    paused: running && !Players.playing
                    from: 0
                    to: 360
                    duration: Motion.ms(4000)
                    loops: Animation.Infinite
                }
            }

            // Reflet fixe (ne tourne pas) : arc clair en haut à gauche
            Canvas {
                anchors.fill: parent
                onWidthChanged: requestPaint()
                onPaint: {
                    var ctx = getContext("2d"), c = width / 2;
                    ctx.reset();
                    var g = ctx.createLinearGradient(0, 0, width, height);
                    g.addColorStop(0.0, "rgba(255,255,255,0.16)");
                    g.addColorStop(0.35, "rgba(255,255,255,0.0)");
                    g.addColorStop(0.65, "rgba(255,255,255,0.0)");
                    g.addColorStop(1.0, "rgba(255,255,255,0.07)");
                    ctx.fillStyle = g;
                    ctx.beginPath(); ctx.arc(c, c, c, 0, 2 * Math.PI); ctx.fill();
                }
            }

            // Bras de lecture : pivot en haut à droite, se pose en lecture
            Item {
                id: tonearm
                width: 12 * pill.s
                height: 12 * pill.s
                x: parent.width - 4 * pill.s
                y: -6 * pill.s
                Rectangle {
                    // pivot
                    anchors.centerIn: parent
                    width: parent.width
                    height: width
                    radius: width / 2
                    color: Theme.cardTop
                    border.width: 1.5
                    border.color: Qt.alpha("white", 0.35)
                }
                Item {
                    id: armBody
                    x: parent.width / 2
                    y: parent.height / 2
                    // lecture : posé sur les sillons ; pause : relevé à côté du disque
                    rotation: Players.playing && panel.vinylOn ? 20 : -12
                    Behavior on rotation { NumberAnimation { duration: Motion.ms(650); easing.type: Easing.InOutCubic } }
                    // tige
                    Rectangle {
                        x: -1.5 * pill.s
                        width: 3 * pill.s
                        height: 62 * pill.s
                        radius: width / 2
                        color: Qt.alpha("white", 0.75)
                    }
                    // tête de lecture
                    Rectangle {
                        x: -4.5 * pill.s
                        y: 58 * pill.s
                        width: 9 * pill.s
                        height: 14 * pill.s
                        radius: 2.5 * pill.s
                        color: pill.mediaTint
                        border.width: 1
                        border.color: Qt.alpha("black", 0.4)
                    }
                }
            }
        }

        Column {
            id: panelHeader
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.top: parent.top
            anchors.topMargin: 12 * pill.s
            anchors.leftMargin: 12 * pill.s
            // Place laissée au tourne-disque à droite
            anchors.rightMargin: (panel.vinylOn ? 12 + 104 + 10 : 12) * pill.s
            spacing: 2 * pill.s
            visible: pill.hasMedia && !panel.compactMode
            transform: Translate { id: headerShift }
            // Changement de morceau : le texte remonte en fondu
            ParallelAnimation {
                id: headerSwap
                NumberAnimation { target: panelHeader; property: "opacity"; from: 0; to: 1; duration: Motion.morph; easing.type: Easing.OutCubic }
                NumberAnimation { target: headerShift; property: "y"; from: 8 * pill.s; to: 0; duration: Motion.morph; easing.type: Easing.OutCubic }
            }

            Text {
                width: parent.width
                text: Players.shownTitle
                elide: Text.ElideMiddle
                color: Theme.cream
                font.family: Theme.font
                font.pixelSize: 13.5 * pill.s
                font.weight: Font.Bold
            }
            Text {
                width: parent.width
                visible: text.length > 0
                text: Players.artist
                elide: Text.ElideRight
                color: Qt.alpha(Theme.cream, 0.72)
                font.family: Theme.font
                font.pixelSize: 10 * pill.s
            }
            Text {
                width: parent.width
                visible: text.length > 0 && text !== Players.title && panel.height >= 150 * pill.s
                text: Players.album
                elide: Text.ElideRight
                color: Qt.alpha(Theme.cream, 0.45)
                font.family: Theme.font
                font.pixelSize: 8.5 * pill.s
            }
        }

        Column {
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.bottom: parent.bottom
            anchors.margins: 10 * pill.s
            spacing: 4 * pill.s
            visible: pill.hasMedia && !panel.compactMode

            Item {
                id: panelSeek
                width: parent.width
                height: (Ui.bold ? 16 : 10) * pill.s
                readonly property bool seekable: Players.lengthSec > 0 && panel.mp && panel.mp.canSeek
                readonly property real frac: Players.lengthSec > 0 ? Math.max(0, Math.min(1, Players.livePos / Players.lengthSec)) : 0

                /** Partie écoulée en onde (style Android), qui s'aplatit en
                 *  pause ; reste en trait droit discret. */
                Canvas {
                    id: panelWave
                    anchors.fill: parent
                    readonly property bool mat: Ui.bold
                    onMatChanged: requestPaint()
                    property real phase: 0
                    property real amp: Players.playing ? 2.2 * pill.s : 0
                    readonly property real frac: panelSeek.frac
                    readonly property color accent: pill.mediaTint
                    Behavior on amp { NumberAnimation { duration: Motion.morph; easing.type: Easing.OutCubic } }
                    NumberAnimation on phase {
                        running: Players.playing && panel.activeCard && pill.hasMedia
                        from: 0
                        to: 2 * Math.PI
                        duration: Motion.ms(1700)
                        loops: Animation.Infinite
                    }
                    onPhaseChanged: requestPaint()
                    onAmpChanged: requestPaint()
                    onFracChanged: requestPaint()
                    onAccentChanged: requestPaint()
                    onWidthChanged: requestPaint()
                    onPaint: {
                        var ctx = getContext("2d");
                        ctx.reset();
                        var mid = height / 2, x1 = width * frac, lw = 2.2 * pill.s;
                        if (mat) {
                            // Material : piste épaisse en pilule, partie lue à la couleur générée, poignée verticale (comme les curseurs de la carte).
                            var th = 8 * pill.s, r = th / 2, hw = 4 * pill.s, gap = 3 * pill.s;
                            var pill_ = function (x0, x1_, y0, y1, rr) {
                                ctx.beginPath();
                                ctx.moveTo(x0 + rr, y0); ctx.lineTo(x1_ - rr, y0); ctx.arcTo(x1_, y0, x1_, y0 + rr, rr);
                                ctx.lineTo(x1_, y1 - rr); ctx.arcTo(x1_, y1, x1_ - rr, y1, rr);
                                ctx.lineTo(x0 + rr, y1); ctx.arcTo(x0, y1, x0, y1 - rr, rr);
                                ctx.lineTo(x0, y0 + rr); ctx.arcTo(x0, y0, x0 + rr, y0, rr);
                                ctx.closePath(); ctx.fill();
                            };
                            ctx.fillStyle = Ui.trackColor;
                            pill_(0, width, mid - r, mid + r, r);
                            ctx.fillStyle = Ui.sliderFill;
                            if (x1 - gap - hw / 2 > r) {
                                if (Ui.material && amp > 0.05) {
                                    // Material : partie lue en onde (s'aplatit en pause), tracée comme un trait épais aux bouts ronds
                                    var xe = x1 - gap - hw / 2, wk = 2 * Math.PI / (26 * pill.s), wa = Math.min(amp, 2.2 * pill.s) * 0.9;
                                    ctx.strokeStyle = Ui.sliderFill;
                                    ctx.lineCap = "round";
                                    ctx.lineWidth = th;
                                    ctx.beginPath();
                                    ctx.moveTo(r, mid + wa * Math.sin(r * wk - phase));
                                    for (var wx = r + 2; wx < xe - r; wx += 2)
                                        ctx.lineTo(wx, mid + wa * Math.sin(wx * wk - phase));
                                    ctx.lineTo(xe - r, mid + wa * Math.sin((xe - r) * wk - phase));
                                    ctx.stroke();
                                } else {
                                    pill_(0, x1 - gap - hw / 2, mid - r, mid + r, r);
                                }
                            }
                            if (Ui.liquid) {
                                // Verre liquide : bouton rond clair à halo d'accent
                                var d = th + 6 * pill.s, cx = Math.max(d / 2, Math.min(width - d / 2, x1));
                                ctx.fillStyle = Qt.alpha(Ui.sliderFill, 0.35);
                                ctx.beginPath(); ctx.arc(cx, mid, d / 2 + 3 * pill.s, 0, 2 * Math.PI); ctx.fill();
                                ctx.fillStyle = Theme.bright;
                                ctx.beginPath(); ctx.arc(cx, mid, d / 2, 0, 2 * Math.PI); ctx.fill();
                                return;
                            }
                            var hh = th + 8 * pill.s;
                            pill_(Math.max(0, Math.min(width - hw, x1 - hw / 2)), Math.max(0, Math.min(width - hw, x1 - hw / 2)) + hw, mid - hh / 2, mid + hh / 2, hw / 2);
                            return;
                        }
                        ctx.lineCap = "round";
                        ctx.lineWidth = lw;
                        ctx.strokeStyle = Qt.alpha(Theme.cream, 0.25);
                        ctx.beginPath();
                        ctx.moveTo(Math.min(width - lw, x1 + 4 * pill.s), mid);
                        ctx.lineTo(width - lw / 2, mid);
                        ctx.stroke();
                        if (x1 > lw) {
                            ctx.strokeStyle = accent;
                            ctx.beginPath();
                            var k = 1 / (6.5 * pill.s);
                            ctx.moveTo(lw / 2, mid + amp * Math.sin(phase));
                            for (var x = lw / 2; x <= x1; x += 1.5)
                                ctx.lineTo(x, mid + amp * Math.sin(x * k + phase));
                            ctx.stroke();
                            // tête de lecture
                            ctx.fillStyle = accent;
                            ctx.beginPath();
                            ctx.arc(x1, mid + amp * Math.sin(x1 * k + phase), 3 * pill.s, 0, 2 * Math.PI);
                            ctx.fill();
                        }
                    }
                }

                /** Piste tactile plus généreuse que le trait visible, pour ne
                 *  pas avoir à viser au pixel près. */
                MouseArea {
                    anchors.fill: parent
                    anchors.topMargin: -6 * pill.s
                    anchors.bottomMargin: -6 * pill.s
                    enabled: panelSeek.seekable
                    cursorShape: Qt.PointingHandCursor
                    onClicked: (mouse) => Players.seekTo(mouse.x / width)
                }
            }

            Item {
                width: parent.width
                height: panelElapsed.implicitHeight
                visible: Players.lengthSec > 0 && panel.height >= 135 * pill.s

                Text {
                    id: panelElapsed
                    anchors.left: parent.left
                    text: panel.fmtTime(Players.livePos)
                    color: Qt.alpha(Theme.cream, 0.7)
                    font.family: Theme.font
                    font.pixelSize: 9 * pill.s
                    font.features: { "tnum": 1 }
                }
                // Temps restant, au centre (même taille et même teinte que le temps écoulé et la durée).
                Text {
                    anchors.horizontalCenter: parent.horizontalCenter
                    text: panel.fmtEnd(Players.lengthSec - Players.livePos)
                    color: Qt.alpha(Theme.cream, 0.7)
                    font.family: Theme.font
                    font.pixelSize: 9 * pill.s
                    font.weight: Font.Medium
                    font.features: { "tnum": 1 }
                }
                Text {
                    anchors.right: parent.right
                    text: panel.fmtTime(Players.lengthSec)
                    color: Qt.alpha(Theme.cream, 0.7)
                    font.family: Theme.font
                    font.pixelSize: 9 * pill.s
                    font.features: { "tnum": 1 }
                }
            }

            Item {
                width: parent.width
                height: panelControls.height

                Row {
                    id: panelControls
                    anchors.horizontalCenter: parent.horizontalCenter
                    spacing: 16 * pill.s

                    // Sans playlist (vidéo seule) : pas de bouton, la barre suffit
                    Item {
                        anchors.verticalCenter: parent.verticalCenter
                        visible: panel.hasPlaylist
                        width: 17 * pill.s
                        height: 17 * pill.s

                        GlyphIcon {
                            anchors.fill: parent
                            name: "prev"
                            color: panelPrevArea.enabled ? Theme.cream : Qt.alpha(Theme.cream, 0.35)
                        }
                        scale: panelPrevArea.pressed ? 0.8 : 1
                        Behavior on scale { NumberAnimation { duration: Math.round(90 * Motion.mult) } }
                        MouseArea {
                            id: panelPrevArea
                            anchors.fill: parent
                            anchors.margins: -6 * pill.s
                            enabled: pill.jellyOnly || (panel.hasPlaylist && panel.mp && panel.mp.canGoPrevious)
                            cursorShape: Qt.PointingHandCursor
                            onClicked: { if (pill.jellyOnly) JellyNow.prev(); else panel.mp.previous(); }
                        }
                    }

                    Rectangle {
                        anchors.verticalCenter: parent.verticalCenter
                        width: 30 * pill.s
                        height: 30 * pill.s
                        radius: width / 2
                        color: pill.mediaTint
                        scale: panelPlayArea.pressed ? 0.88 : 1
                        Behavior on scale { NumberAnimation { duration: Math.round(90 * Motion.mult) } }

                        GlyphIcon {
                            anchors.centerIn: parent
                            width: 14 * pill.s
                            height: 14 * pill.s
                            name: (pill.jellyOnly ? !JellyNow.paused : Players.playing) ? "pause" : "play"
                            color: Theme.cream
                        }
                        MouseArea {
                            id: panelPlayArea
                            anchors.fill: parent
                            enabled: pill.jellyOnly || (panel.mp && panel.mp.canTogglePlaying)
                            cursorShape: Qt.PointingHandCursor
                            // Jellyfin ne s'annonce pas à MPRIS : sa pause passe par le serveur / la touche Espace (JellyNow).
                            onClicked: { if (pill.jellyOnly) JellyNow.toggle(); else panel.mp.togglePlaying(); }
                        }
                    }

                    // Sans playlist (vidéo seule) : pas de bouton, la barre suffit
                    Item {
                        anchors.verticalCenter: parent.verticalCenter
                        visible: panel.hasPlaylist
                        width: 17 * pill.s
                        height: 17 * pill.s

                        GlyphIcon {
                            anchors.fill: parent
                            name: "next"
                            color: panelNextArea.enabled ? Theme.cream : Qt.alpha(Theme.cream, 0.35)
                        }
                        scale: panelNextArea.pressed ? 0.8 : 1
                        Behavior on scale { NumberAnimation { duration: Math.round(90 * Motion.mult) } }
                        MouseArea {
                            id: panelNextArea
                            anchors.fill: parent
                            anchors.margins: -6 * pill.s
                            enabled: pill.jellyOnly || (panel.hasPlaylist && panel.mp && panel.mp.canGoNext)
                            cursorShape: Qt.PointingHandCursor
                            onClicked: { if (pill.jellyOnly) JellyNow.next(); else panel.mp.next(); }
                        }
                    }

                }

                // Vidéo locale (mpv) : le logo × ferme le lecteur (MPRIS Quit si accepté, sinon on arrête mpv).
                Item {
                    anchors.right: parent.right
                    anchors.verticalCenter: parent.verticalCenter
                    visible: Players.video !== null
                    width: 17 * pill.s
                    height: 17 * pill.s
                    GlyphIcon {
                        anchors.fill: parent
                        name: "close"
                        color: panelQuitArea.containsMouse ? Theme.stateBad : Qt.alpha(Theme.cream, 0.7)
                        stroke: 1.9
                        Behavior on color { ColorAnimation { duration: Motion.fast } }
                    }
                    scale: panelQuitArea.pressed ? 0.8 : 1
                    Behavior on scale { NumberAnimation { duration: Math.round(90 * Motion.mult) } }
                    MouseArea {
                        id: panelQuitArea
                        anchors.fill: parent
                        anchors.margins: -6 * pill.s
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: {
                            if (panel.mp && panel.mp.canQuit)
                                panel.mp.quit();
                            else
                                Quickshell.execDetached(["pkill", "-x", "mpv"]);
                        }
                    }
                    Tooltip { s: pill.s; placement: "above"; title: "Quitter la vidéo"; show: panelQuitArea.containsMouse }
                }
            }
        }

        // ── Présentation compacte (bande basse ou petit carré) ──
        Item {
            id: compactRow
            visible: pill.hasMedia && panel.compactMode
            anchors.fill: parent
            anchors.margins: 8 * pill.s
            anchors.bottomMargin: 10 * pill.s

            // Pochette nette aux coins arrondis (bande seulement)
            Item {
                id: cArtBox
                visible: !panel.miniMode && compactRow.height >= 28 * pill.s
                anchors.left: parent.left
                anchors.verticalCenter: parent.verticalCenter
                width: visible ? Math.min(parent.height, 64 * pill.s) : 0
                height: width
                Image {
                    id: cArt
                    anchors.fill: parent
                    source: Players.artUrl
                    fillMode: Image.PreserveAspectCrop
                    asynchronous: true
                    sourceSize: Qt.size(128, 128)
                    visible: false
                }
                Item {
                    id: cArtMask
                    anchors.fill: parent
                    layer.enabled: true
                    visible: false
                    Rectangle { anchors.fill: parent; radius: 9 * pill.s; color: "black" }
                }
                MultiEffect {
                    anchors.fill: parent
                    visible: cArt.status === Image.Ready
                    source: cArt
                    maskEnabled: true
                    maskSource: cArtMask
                    maskThresholdMin: 0.5
                    maskSpreadAtMin: 1.0
                }
                Rectangle {
                    anchors.fill: parent
                    visible: cArt.status !== Image.Ready
                    radius: 9 * pill.s
                    color: Qt.alpha(pill.mediaTint, 0.35)
                    GlyphIcon { anchors.centerIn: parent; width: parent.width * 0.45; height: width; name: "music"; color: Theme.cream }
                }
            }

            Column {
                visible: !panel.miniMode
                anchors.left: cArtBox.right
                anchors.leftMargin: cArtBox.width > 0 ? 10 * pill.s : 2 * pill.s
                anchors.right: cCtl.left
                anchors.rightMargin: 8 * pill.s
                anchors.verticalCenter: parent.verticalCenter
                spacing: 1 * pill.s
                Text {
                    width: parent.width
                    text: Players.shownTitle
                    elide: Text.ElideRight
                    color: Theme.cream
                    font.family: Theme.font
                    font.pixelSize: 12 * pill.s
                    font.weight: Font.Bold
                }
                Text {
                    width: parent.width
                    visible: text.length > 0
                    text: Players.artist
                    elide: Text.ElideRight
                    color: Qt.alpha(Theme.cream, 0.72)
                    font.family: Theme.font
                    font.pixelSize: 9.5 * pill.s
                }
            }

            Row {
                id: cCtl
                x: panel.miniMode ? (parent.width - width) / 2 : parent.width - width
                anchors.verticalCenter: parent.verticalCenter
                spacing: 10 * pill.s
                Item {
                    anchors.verticalCenter: parent.verticalCenter
                    visible: panel.hasPlaylist && !panel.miniMode && compactRow.width >= 210 * pill.s
                    width: 15 * pill.s
                    height: 15 * pill.s
                    GlyphIcon { anchors.fill: parent; name: "prev"; color: cPrev.enabled ? Theme.cream : Qt.alpha(Theme.cream, 0.35) }
                    MouseArea {
                        id: cPrev
                        anchors.fill: parent
                        anchors.margins: -6 * pill.s
                        enabled: pill.jellyOnly || (panel.mp && panel.mp.canGoPrevious)
                        cursorShape: Qt.PointingHandCursor
                        onClicked: { if (pill.jellyOnly) JellyNow.prev(); else panel.mp.previous(); }
                    }
                }
                Rectangle {
                    anchors.verticalCenter: parent.verticalCenter
                    width: Math.min(30 * pill.s, compactRow.height)
                    height: width
                    radius: width / 2
                    color: pill.mediaTint
                    scale: cPlay.pressed ? 0.88 : 1
                    Behavior on scale { NumberAnimation { duration: Math.round(90 * Motion.mult) } }
                    GlyphIcon {
                        anchors.centerIn: parent
                        width: parent.width * 0.46
                        height: width
                        name: (pill.jellyOnly ? !JellyNow.paused : Players.playing) ? "pause" : "play"
                        color: Theme.cream
                    }
                    MouseArea {
                        id: cPlay
                        anchors.fill: parent
                        enabled: pill.jellyOnly || (panel.mp && panel.mp.canTogglePlaying)
                        cursorShape: Qt.PointingHandCursor
                        onClicked: { if (pill.jellyOnly) JellyNow.toggle(); else panel.mp.togglePlaying(); }
                    }
                }
                Item {
                    anchors.verticalCenter: parent.verticalCenter
                    visible: panel.hasPlaylist && !panel.miniMode
                    width: 15 * pill.s
                    height: 15 * pill.s
                    GlyphIcon { anchors.fill: parent; name: "next"; color: cNext.enabled ? Theme.cream : Qt.alpha(Theme.cream, 0.35) }
                    MouseArea {
                        id: cNext
                        anchors.fill: parent
                        anchors.margins: -6 * pill.s
                        enabled: pill.jellyOnly || (panel.mp && panel.mp.canGoNext)
                        cursorShape: Qt.PointingHandCursor
                        onClicked: { if (pill.jellyOnly) JellyNow.next(); else panel.mp.next(); }
                    }
                }
            }
        }
        // Avancement : fin trait en bas de la bande
        Rectangle {
            visible: pill.hasMedia && panel.compactMode && Players.lengthSec > 0
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.bottom: parent.bottom
            anchors.leftMargin: 10 * pill.s
            anchors.rightMargin: 10 * pill.s
            anchors.bottomMargin: 4 * pill.s
            height: 3 * pill.s
            radius: height / 2
            color: Qt.alpha(Theme.cream, 0.18)
            Rectangle {
                width: parent.width * (Players.lengthSec > 0 ? Math.max(0, Math.min(1, Players.livePos / Players.lengthSec)) : 0)
                height: parent.height
                radius: height / 2
                color: pill.mediaTint
            }
        }
    }

    /**
     * Survoler [[wifiBubble]] révèle cette petite carte détachée flottant en
     * dessous : un coup d'œil rapide au réseau wifi et à l'appareil bluetooth
     * sans ouvrir [[WifiSurface]]/[[BtSurface]] en entier. Même minuterie de
     * persistance pour que traverser l'écart entre bulle et carte ne la fasse
     * jamais clignoter fermée.
     */
    readonly property bool wifiHoverActive: wifiBubbleArea.containsMouse || wifiCard.wifiCardHoverRef.hovered || ccSideHover.hovered
    property bool wifiCardOpen: false
    /** Poussé depuis shell.qml (Mod+Alt+N -> IPC wifiCard) : garde la carte
     *  ouverte indépendamment du survol, pour l'ouvrir/fermer au clavier sans
     *  passer la souris sur la bulle. */
    property bool wifiCardForced: false
    /**
     * Rafraîchit la liste Wi-Fi depuis la tuile compacte, sans passer par
     * WifiSurface (qui ne vit que pendant que sa sous-page est ouverte). nmcli
     * rescan ne bloque pas (retourne aussitôt) donc wifiScanning est piloté
     * par un minuteur plutôt que par l'état du process — même découplage que
     * WifiSurface.startScan/scanTimer, dupliqué ici plutôt que partagé.
     */
    property bool wifiScanning: false
    Process {
        id: wifiRescanProc
        command: ["nmcli", "dev", "wifi", "rescan"]
    }
    Timer {
        id: wifiRescanTimer
        interval: 4000
        onTriggered: pill.wifiScanning = false
    }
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
        wifi: 1, bt: 1, sysmon: 1, battery: 1, power: 1, wifiinfo: 1, hyprsunset: 1,
        update: 1,
        nettest: 1, homepage: 1
    })
    readonly property bool subSettingsLike: wifiCardView !== "" && wifiCardView !== "wifi" && wifiCardView !== "bt"
        && wifiCardView !== "sysmon" && wifiCardView !== "battery" && wifiCardView !== "power"
        && wifiCardView !== "wifiinfo" && wifiCardView !== "hyprsunset"
    /** Seul chemin pour changer de sous-vue : la surface en place est
     *  d'abord fermée (open = false → son onActiveChanged de sortie tourne :
     *  arrêt du scan wifi, sondes Sysmon...) avant que le Loader ne la
     *  détruise, sinon ces effets de bord survivraient à la vue. */
    function setWifiCardView(view) {
        if (view === wifiCardView)
            return;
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
            wifiCardOpen = true;
        } else {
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

    Rectangle {
        id: body
        anchors.fill: parent

        /**
         * The strip docks flush to the screen edge, so its top corners square
         * off against the edge while the bottom corners stay rounded.
         */
        property real topFlat: pill.stripBar ? 1 : 0
        Behavior on topFlat { NumberAnimation { duration: Motion.morph; easing.type: Motion.easeMorph; easing.bezierCurve: Motion.morphCurve } }

        /** Bande au repos : pas de liseré ni de bout rond (plus de « cercle »), seulement le bas arrondi
         *  d'une encoche, comme chez ukishima. */
        readonly property bool notch: pill.stripBar && pill.mode === "rest"
        radius: pill.morphRadius
        topLeftRadius: pill.morphRadius * (1 - topFlat)
        topRightRadius: pill.morphRadius * (1 - topFlat)
        bottomLeftRadius: pill.morphRadius * (notch ? 0.62 : 1)
        bottomRightRadius: pill.morphRadius * (notch ? 0.62 : 1)
        border.width: Ui.flat ? (0) : (notch ? 0 : 1)
        /** Léger liseré teinté tant qu'une carte (wifi ou média) est ouverte :
         *  avant, rien sur le pill lui-même ne signalait qu'une carte était
         *  affichée à côté de lui — seule la carte changeait d'opacité. La
         *  carte média avait été oubliée à l'ajout de ce liseré. */
        border.color: Ui.flat ? ("transparent") : ((pill.wifiCardOpen || pill.mediaCardOpen) ? Qt.alpha(Theme.vermLit, 0.5) : Theme.border)
        Behavior on border.color { ColorAnimation { duration: Motion.fast } }
        /**
         * Même effet verre que [[wifiCard]], suivant Ui.fillAlpha comme
         * elle : toute l'île se lit comme une seule famille "verre dépoli"
         * cohérente, réglable au même endroit (Interface > transparence).
         */
        /** Style Material : au repos la FORME de l'île ondule (bord qui rentre et sort), au repos comme au survol ; dès qu'elle
         *  s'ouvre (toast, carte, etc.), l'onde s'aplatit et on retrouve la forme lisse. Pas en Bande (collée au bord). */
        readonly property real waveAmp: Ui.wavy && !pill.stripBar && !pill.hidden && (pill.mode === "rest" || pill.mode === "hover") ? 1.4 * pill.s : 0
        property real waveShown: waveAmp
        Behavior on waveShown { NumberAnimation { duration: Motion.fast; easing.type: Motion.easeStandard } }
        readonly property bool waving: waveShown > 0.02
        // Quand l'onde est active, c'est WavyShape (plus bas) qui peint le fond.
        color: "transparent"
        gradient: waving ? null : bodyGlass
        Gradient {
            id: bodyGlass
            GradientStop { position: 0.0; color: Ui.liquid ? Ui.glassTop : (Ui.flat ? (Qt.alpha(Theme.cardTop, Ui.material ? 1 : Ui.fillAlpha)) : (Qt.alpha(Theme.cardTop, Ui.material ? 1 : Ui.fillAlpha))) }
            GradientStop { position: 1.0; color: Ui.liquid ? Ui.glassBot : (Ui.flat ? (Qt.alpha(Theme.cardTop, Ui.material ? 1 : Ui.fillAlpha)) : (Qt.alpha(Theme.cardBot, Ui.material ? 1 : Ui.fillAlpha))) }
        }
        WavyShape {
            anchors.fill: parent
            visible: body.waving
            s: pill.s
            radius: body.radius
            fill: Qt.alpha(Theme.cardTop, 1)
            amp: body.waveShown
        }

        /**
         * The live drop shadow keeps an offscreen render of the whole body on
         * every monitor. Drag it off entirely while the pill is auto-hidden
         * off-screen (nobody sees the shadow there) — the layer's FBO and the
         * per-frame update only exist while the pill is actually visible.
         */
        layer.enabled: !pill.morphing && !pill.hidden
        layer.effect: MultiEffect {
            shadowEnabled: true
            shadowColor: Qt.rgba(0, 0, 0, Ui.flat ? Theme.shadowOpacity * 0.9 : Theme.shadowOpacity)
            shadowBlur: Ui.flat ? 1.0 : 0.7
            shadowVerticalOffset: (Ui.flat ? 5 : 3) * pill.s
        }

        Rectangle {
            anchors.top: parent.top
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.topMargin: 1
            anchors.leftMargin: body.radius * 0.6
            anchors.rightMargin: body.radius * 0.6
            height: 1
            color: Ui.flat ? ("transparent") : (Theme.sheen)
        }

    }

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
        return restKanji.mapToItem(pill, restKanji.width / 2, restKanji.height / 2);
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
        const w = pill.v2 ? dynHover.wsRef : ws;
        if (!pill.v2 && soulTarget === "ws" && soulWsIndex >= 0) {
            void ws.activeName;
            void ws.width;
            const p = ws.mapToItem(pill, ws.slotCenterX(soulWsIndex), ws.height / 2);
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
    readonly property real inputPadRight: Math.max(wifiBubble.shown ? wifiBubble.bubR * 2 + 20 * s : 0, wifiCardPad,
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
        mediaPeek.open ? -mediaPeek.x : 0,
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
        mediaPeek.open ? 8 * s + mediaPeek.height : 0,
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
            const art = pill.stripBar && stripArt.visible ? pill.mapToItem(stripArt, ep.position.x, ep.position.y) : null;
            const onArt = art !== null && art.x >= -6 * pill.s && art.x <= stripArt.width + 6 * pill.s
                && art.y >= -6 * pill.s && art.y <= stripArt.height + 6 * pill.s;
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

    property var installQueue: []

    /** Replie filtre de nuit/veille sous "Plus de réglages" dans la carte
     *  wifi, pour garder la carte courte (voir moreSettingsCol). */
    property bool moreSettingsOpen: false

    /** Fichiers video deposes sur l'ile en attente du choix de dossier
     *  (voir [[jellyChooser]]) : X / Films / Series, memes categories que
     *  jellysync-watch.sh. Une simple copie dans le bon sous-dossier de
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
    /** Memes extensions video que jellysync-watch.sh (EXT_OK), moins .ts qui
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
     *  vers-jelly/ (jellysync-watch.sh le filtre par EXT_OK), rien de cassé. */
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

    Item {
        id: rest
        anchors.fill: parent
        opacity: (pill.expanded || pill.dragActive || pill.mode === "toast" || pill.mode === "auth" || pill.mode === "clip" || pill.mode === "usbunlock" || pill.mode === "archmenu" || pill.mode === "keyring" || pill.mode === "powercount" || pill.mode === "wipeconfirm" || pill.mode === "battalert" || pill.mode === "jellychoose" || pill.mode === "recrename" || pill.mode === "quickChoose" || pill.mode === "quickCount") ? 0 : Math.pow(pill.morphCloseness, 1.5)
        visible: opacity > 0.01
        Behavior on opacity { NumberAnimation { duration: pill.mode === "rest" ? Motion.fast : Math.round(260 * Motion.mult) } }

        /**
         * Strip face: one compact pill of status hanging from the top edge. A
         * live cava spark leads, then the red recording chip, and finally
         * weekday, time, workspace, layout and battery. The visualizer folds
         * away as the width budget tightens; the row is centred so the pill
         * hugs the screen top like a notch. Width is pill.stripFaceW, not the
         * row's implicit width.
         *
         * The active-workspace number is served by the hover `ws` instance
         * (Phase 4 dedupe): it is always alive, so the number is current the
         * moment this mode is shown, and its `enabled: hover.live` only gates
         * the dot MouseAreas, never its hyprctl watcher.
         */
        Row {
            id: stripFace
            visible: pill.faceFree && pill.stripBar
            anchors.centerIn: parent
            spacing: pill.stripGap

            /** Durée commune (ScreenRec.elapsed, figée pendant la pause). */
            readonly property int recSecs: ScreenRec.elapsed
            readonly property string recTime: {
                const m = Math.floor(recSecs / 60);
                const s = recSecs % 60;
                return (m < 10 ? "0" + m : "" + m) + ":" + (s < 10 ? "0" + s : "" + s);
            }

            Rectangle {
                id: stripArt
                anchors.verticalCenter: parent.verticalCenter
                visible: pill.stripMedia
                width: pill.stripArtW
                height: pill.stripArtW
                radius: 5 * pill.s
                color: Theme.tileBg
                clip: true
                // Logo de l'appli (jellyfin, youtube, mpv, telegram…) : plus lisible qu'une pochette minuscule.
                GlyphIcon {
                    anchors.centerIn: parent
                    forceMaterial: true
                    visible: pill.stripBrand !== ""
                    width: parent.width - 6 * pill.s
                    height: parent.height - 6 * pill.s
                    name: pill.stripBrand
                    color: pill.stripBrandColor
                    stroke: 1.8
                }
                Image {
                    id: stripArtImg
                    anchors.fill: parent
                    source: Players.has ? Players.artUrl : JellyNow.art
                    sourceSize: Qt.size(Math.ceil(width * 2), Math.ceil(height * 2))
                    fillMode: Image.PreserveAspectCrop
                    asynchronous: true
                    visible: status === Image.Ready && pill.stripBrand === ""
                }
                /** Pas de pochette : l'icône de l'appli qui joue la remplace. */
                Image {
                    id: stripArtIcon
                    anchors.centerIn: parent
                    width: parent.width - 8 * pill.s
                    height: parent.height - 8 * pill.s
                    source: Players.appIconFor(Players.active)
                    sourceSize: Qt.size(Math.ceil(width * 2), Math.ceil(height * 2))
                    fillMode: Image.PreserveAspectFit
                    asynchronous: true
                    smooth: true
                    visible: pill.stripBrand === "" && stripArtImg.status !== Image.Ready && status === Image.Ready
                }
                // Clic sur le logo : ouvre la carte lecture (le TapHandler du pill s'en charge, pour ne pas la basculer deux fois).
                HoverHandler { cursorShape: Qt.PointingHandCursor }
            }


            Row {
                id: stripRec
                anchors.verticalCenter: parent.verticalCenter
                visible: ScreenRec.recording
                spacing: 6 * pill.s

                Rectangle {
                    anchors.verticalCenter: parent.verticalCenter
                    width: 9 * pill.s
                    height: 9 * pill.s
                    radius: width / 2
                    color: Theme.verm
                }

                Text {
                    id: stripRecTime
                    anchors.verticalCenter: parent.verticalCenter
                    text: stripFace.recTime
                    color: Theme.cream
                    font.family: Theme.font
                    font.pixelSize: 11.5 * pill.s
                    font.weight: Font.DemiBold
                    font.features: ({ "tnum": 1 })
                }
            }

            Text {
                id: stripTime
                anchors.verticalCenter: parent.verticalCenter
                text: clock.hhmm
                color: Theme.cream
                font.family: Theme.font
                font.pixelSize: 17 * pill.s
                font.weight: Font.DemiBold
                font.features: { "tnum": 1 }
            }
            /** Transfert en cours : nom, pourcentage et minutes restantes, discret, juste après l'heure (Réglages › Apparence › « Transferts dans l'île »). */
            Text {
                id: stripEta
                visible: Flags.xferIsland && Activity.count > 0
                anchors.verticalCenter: parent.verticalCenter
                width: Math.min(implicitWidth, 190 * pill.s)
                elide: Text.ElideRight
                text: Activity.line
                color: Theme.subtle
                font.family: Theme.font
                font.pixelSize: 10.5 * pill.s
                font.weight: Font.Medium
                font.features: { "tnum": 1 }
            }
            /** Espace actif en simple chiffre, comme la Bande de ukishima (pas les repères de l'île). */
            Workspaces {
                id: stripWs
                visible: !pill.stripMin
                anchors.verticalCenter: parent.verticalCenter
                width: implicitWidth
                screenName: pill.screenName
                s: pill.s * 0.85
                enabled: false
            }
            SignalBars {
                id: stripSig
                visible: !pill.stripMin
                anchors.verticalCenter: parent.verticalCenter
                s: pill.s
                level: pill.wifiLevel
                on: pill.wifiOn && pill.wifiActive !== null
                HoverHandler { cursorShape: Qt.PointingHandCursor }
                TapHandler { onTapped: pill.requestSurface("wifi") }
            }
            Row {
                id: stripBat
                visible: !pill.stripMin && Battery.present
                anchors.verticalCenter: parent.verticalCenter
                spacing: 4 * pill.s
                BatteryGlyph {
                    s: pill.s
                    anchors.verticalCenter: parent.verticalCenter
                }
            }
            PrivacyDots {
                id: stripDots
                s: pill.s
                visible: any
                anchors.verticalCenter: parent.verticalCenter
            }
            HiddenTray {
                id: stripTray
                visible: Flags.hiddenTray && count > 0
                anchors.verticalCenter: parent.verticalCenter
                s: pill.s
                compact: pill.stripMin
            }
        }



        Row {
            id: restRow
            visible: !pill.stripBar
            anchors.centerIn: parent
            spacing: 9 * pill.s
            Item {
                id: restKanji
                visible: pill.faceFree && pill.face === "minimal"
                anchors.verticalCenter: parent.verticalCenter
                // Largeur/hauteur a 0 : le glyphe 時 et le visualiseur audio qui
                // vivaient ici ont ete retires (plus utilises), ne reste que ce
                // point d'ancrage pour wakePoint (plus bas), qui vise le centre
                // de restKanji pour que le halo Ame s'y condense au repos.
                width: 0
                height: 0
            }
            Text {
                visible: pill.faceFree && (pill.face === "minimal" || pill.v2)
                anchors.verticalCenter: parent.verticalCenter
                text: clock.hhmm
                color: Theme.cream
                font.family: Theme.font
                font.pixelSize: 16 * pill.s
                font.weight: Font.DemiBold
                font.features: { "tnum": 1 }

                /** Notifications non lues : petite pastille discrète juste après l'heure (secondes comprises), comme sur Android,
                 *  dans la couleur de l'appli. Posée sur l'espacement de la ligne : n'élargit pas l'île. Absente en « Ne pas déranger ». */
                Rectangle {
                    readonly property bool on: false   // pastille de notifications non lues retirée à la demande de l'utilisateur
                    x: parent.width + 3 * pill.s
                    y: 2 * pill.s
                    width: 4 * pill.s
                    height: width
                    radius: width / 2
                    color: Notifs.unreadApps.length && Notifs.unreadApps[0].color ? Notifs.unreadApps[0].color : Theme.vermLit
                    opacity: on ? 0.9 : 0
                    scale: on ? 1 : 0.3
                    visible: opacity > 0.01
                    Behavior on opacity { NumberAnimation { duration: Motion.fast } }
                    Behavior on scale { NumberAnimation { duration: Motion.fast; easing.type: Motion.easeStandard } }
                }
            }
            /** Transfert en cours : nom, pourcentage et minutes restantes, discret, juste après l'heure (Réglages › Apparence › « Transferts dans l'île »). */
            Text {
                visible: pill.faceFree && (pill.face === "minimal" || pill.v2) && Flags.xferIsland && Activity.count > 0
                anchors.verticalCenter: parent.verticalCenter
                width: Math.min(implicitWidth, 190 * pill.s)
                elide: Text.ElideRight
                text: Activity.line
                color: Theme.subtle
                font.family: Theme.font
                font.pixelSize: 10.5 * pill.s
                font.weight: Font.Medium
                font.features: { "tnum": 1 }
            }
            PrivacyDots {
                s: pill.s
                visible: pill.faceFree && any
                anchors.verticalCenter: parent.verticalCenter
            }
            HiddenTray {
                id: restTray
                visible: pill.faceFree && Flags.hiddenTray && count > 0
                anchors.verticalCenter: parent.verticalCenter
                s: pill.s
                compact: pill.face === "minimal" || pill.v2
            }
        }

        PrivacyDots {
            s: pill.s * 0.8
            visible: !pill.faceFree && any
            anchors.right: parent.right
            anchors.rightMargin: 7 * pill.s
            anchors.verticalCenter: parent.verticalCenter
        }

        // Scratchpad affiché (tous les modes, bande comprise) : avertissement
        // bien visible à la place de l'heure (témoin lumineux qui pulse + nom de l'appli), avec un
        // petit rebond à l'ouverture.
        // Rendez-vous imminent (Agenda.soon) : titre + temps restant à la place
        // de l'heure, barre qui se remplit jusqu'au début.
        Row {
            id: agendaTag
            visible: pill.agendaShown
            anchors.centerIn: parent
            spacing: 6 * pill.s
            GlyphIcon {
                anchors.verticalCenter: parent.verticalCenter
                width: 14 * pill.s
                height: 14 * pill.s
                name: "clock"
                color: Theme.vermLit
                stroke: 1.8
            }
            Text {
                anchors.verticalCenter: parent.verticalCenter
                width: Math.min(implicitWidth, 190 * pill.s)
                elide: Text.ElideRight
                text: Agenda.soon ? Agenda.soon.text : ""
                color: Theme.cream
                font.family: Theme.font
                font.pixelSize: 13 * pill.s
                font.weight: Font.DemiBold
            }
            Text {
                anchors.verticalCenter: parent.verticalCenter
                text: "· " + Agenda.soonLabel(Agenda.soon)
                color: Theme.vermLit
                font.family: Theme.font
                font.pixelSize: 12 * pill.s
                font.weight: Font.DemiBold
                font.features: { "tnum": 1 }
            }
        }
        Rectangle {
            visible: pill.agendaShown
            anchors.left: parent.left
            anchors.bottom: parent.bottom
            anchors.leftMargin: 18 * pill.s
            anchors.bottomMargin: 5 * pill.s
            width: (parent.width - 36 * pill.s) * (Agenda.soon ? Agenda.soon.progress : 0)
            height: 2 * pill.s
            radius: 1 * pill.s
            color: Qt.alpha(Theme.vermLit, 0.7)
            Behavior on width { NumberAnimation { duration: Motion.standard } }
        }

        // Fenêtre masquée avec Mod : même témoin que le scratchpad ouvert (point
        // qui pulse + texte à la place de l'heure), pendant 3 s — à l'instant du
        // masquage, et au retour sur son espace après plus de 10 min.
        Row {
            id: hiddenTag
            visible: pill.hiddenTagShown
            anchors.centerIn: parent
            spacing: 7 * pill.s
            onVisibleChanged: if (visible) hiddenPop.restart()
            SequentialAnimation {
                id: hiddenPop
                NumberAnimation { target: hiddenTag; property: "scale"; from: 0.8; to: 1.08; duration: Motion.fast; easing.type: Easing.OutCubic }
                NumberAnimation { target: hiddenTag; property: "scale"; to: 1; duration: Motion.fast; easing.type: Easing.InOutSine }
            }
            Rectangle {
                anchors.verticalCenter: parent.verticalCenter
                width: 7 * pill.s
                height: width
                radius: width / 2
                color: Theme.vermLit
                SequentialAnimation on opacity {
                    running: hiddenTag.visible
                    loops: Animation.Infinite
                    NumberAnimation { from: 1; to: 0.35; duration: Motion.ms(900); easing.type: Easing.InOutSine }
                    NumberAnimation { from: 0.35; to: 1; duration: Motion.ms(900); easing.type: Easing.InOutSine }
                }
            }
            Text {
                anchors.verticalCenter: parent.verticalCenter
                text: HiddenWindows.tagMain
                color: Theme.cream
                font.family: Theme.font
                font.pixelSize: 14 * pill.s
                font.weight: Font.DemiBold
            }
        }

        // Action du menu Arch : logo + étape en cours (barre indéterminée en bas), puis « terminé » / « échec » 6 s.
        Row {
            id: taskTag
            visible: pill.taskTagShown
            anchors.centerIn: parent
            spacing: 8 * pill.s
            onVisibleChanged: if (visible) taskPop.restart()
            SequentialAnimation {
                id: taskPop
                NumberAnimation { target: taskTag; property: "scale"; from: 0.8; to: 1.06; duration: Motion.fast; easing.type: Easing.OutCubic }
                NumberAnimation { target: taskTag; property: "scale"; to: 1; duration: Motion.fast; easing.type: Easing.InOutSine }
            }
            GlyphIcon {
                anchors.verticalCenter: parent.verticalCenter
                width: 16 * pill.s; height: 16 * pill.s
                name: ArchMenu.tagState === 2 ? "check" : (ArchMenu.tagState === 3 ? "alert" : ArchMenu.tagGlyph)
                color: ArchMenu.tagState === 2 ? Theme.stateGood : (ArchMenu.tagState === 3 ? Theme.stateBad : Theme.vermLit)
                stroke: 1.9
            }
            Text {
                anchors.verticalCenter: parent.verticalCenter
                text: ArchMenu.tagText
                color: ArchMenu.tagState === 3 ? Theme.stateBad : Theme.cream
                font.family: Theme.font
                font.pixelSize: 13 * pill.s
                font.weight: Font.DemiBold
            }
        }
        /** Avancement connu (synchro GitHub : dépôt i sur n) : même ligne que les transferts, ondulée en Material (« Progression ondulée »). */
        ProgressLine {
            visible: pill.taskTagLine && ArchMenu.tagState === 1 && ArchMenu.tagFrac >= 0
            anchors.left: parent.left; anchors.right: parent.right; anchors.bottom: parent.bottom
            anchors.leftMargin: 18 * pill.s; anchors.rightMargin: 18 * pill.s; anchors.bottomMargin: 4 * pill.s
            s: pill.s
            frac: ArchMenu.tagFrac
        }
        Item {
            visible: pill.taskTagLine && ArchMenu.tagState === 1 && ArchMenu.tagFrac < 0
            anchors.left: parent.left; anchors.right: parent.right; anchors.bottom: parent.bottom
            anchors.leftMargin: 18 * pill.s; anchors.rightMargin: 18 * pill.s; anchors.bottomMargin: 5 * pill.s
            height: 2 * pill.s
            clip: true
            Rectangle { anchors.fill: parent; radius: height / 2; color: Qt.alpha(Theme.vermLit, 0.22) }
            Rectangle {
                id: taskSeg
                width: parent.width * 0.3; height: parent.height; radius: height / 2
                color: Qt.alpha(Theme.vermLit, 0.85)
                SequentialAnimation on x {
                    running: pill.taskTagLine && ArchMenu.tagState === 1; loops: Animation.Infinite
                    NumberAnimation { from: -taskSeg.width; to: taskSeg.parent.width; duration: 1100; easing.type: Easing.InOutCubic }
                }
            }
        }

        Row {
            id: specialTag
            visible: pill.specialView !== "" && !pill.hiddenTagShown
            anchors.centerIn: parent
            spacing: 7 * pill.s
            onVisibleChanged: if (visible) specialPop.restart()
            SequentialAnimation {
                id: specialPop
                NumberAnimation { target: specialTag; property: "scale"; from: 0.8; to: 1.08; duration: Motion.fast; easing.type: Easing.OutCubic }
                NumberAnimation { target: specialTag; property: "scale"; to: 1; duration: Motion.fast; easing.type: Easing.InOutSine }
            }
            Rectangle {
                anchors.verticalCenter: parent.verticalCenter
                width: 7 * pill.s
                height: width
                radius: width / 2
                color: Theme.vermLit
                SequentialAnimation on opacity {
                    running: specialTag.visible
                    loops: Animation.Infinite
                    NumberAnimation { from: 1; to: 0.35; duration: Motion.ms(900); easing.type: Easing.InOutSine }
                    NumberAnimation { from: 0.35; to: 1; duration: Motion.ms(900); easing.type: Easing.InOutSine }
                }
            }
            Text {
                anchors.verticalCenter: parent.verticalCenter
                text: pill.specialView
                color: Theme.cream
                font.family: Theme.font
                font.pixelSize: 15 * pill.s
                font.weight: Font.DemiBold
            }
        }
    }

    KbLayout {
        id: kbLayout
    }

    /**
     * Dynamic V2 : l'heure est UN SEUL élément qui voyage — grosse en haut à gauche de la carte de survol, elle glisse et
     * rétrécit vers le coin haut-gauche du centre de contrôle (et revient au clic sur elle), au lieu de s'effacer pour
     * réapparaître ailleurs. Taille animée par `scale` (pas par pixelSize : entier, saccadé).
     */
    Text {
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
                Quickshell.execDetached(["qs", "-p", Quickshell.env("HOME") + "/.config/quickshell/dynamique-island",
                    "ipc", "call", "dynamique-island", "wifiCard", pill.screenName]);
            }
        }
    }

    Item {
        id: hover
        anchors.fill: parent
        opacity: pill.mode === "hover" ? Math.pow(pill.morphCloseness, 1.2) : 0
        visible: true
        Behavior on opacity { NumberAnimation { duration: pill.mode === "hover" ? Motion.fast : 40 } }

        readonly property bool live: pill.mode === "hover"

        /** Dynamic V2 : petite carte de survol, voir components/DynamicHover.qml. Le clic ouvre le centre de contrôle (l'île grandit). */
        DynamicHover {
            id: dynHover
            visible: pill.v2
            tint: pill.mediaTint
            anchors.fill: parent
            s: pill.s
            live: hover.live && pill.v2
            date: clock.dateLong + pill.xferSuffix
            now: clock.now
            rightW: pill.hoverRightW
            events: pill.hoverEvents
            eventH: pill.hoverEventH
            privacyH: pill.hoverPrivacyH
            screenName: pill.screenName
            clockH: v2Clock.implicitHeight * v2Clock.hoverScale
            onOpenControl: Quickshell.execDetached(["qs", "-p", Quickshell.env("HOME") + "/.config/quickshell/dynamique-island",
                "ipc", "call", "dynamique-island", "wifiCard", pill.screenName])
            onOpenMedia: pill.requestSurface("media")
            onOpenWeather: pill.requestSurface("weather")
            onOpenCalendar: pill.requestSurface("calendar")
        }

        PrivacyLines {
            visible: !pill.v2 && pill.hoverPrivacyH > 0
            anchors.horizontalCenter: parent.horizontalCenter
            anchors.bottom: parent.bottom
            anchors.bottomMargin: 5 * pill.s
            s: pill.s
            live: hover.live
            maxW: hover.width - 48 * pill.s
        }

        Row {
            id: hoverRow
            visible: !pill.v2
            anchors.centerIn: parent
            anchors.verticalCenterOffset: -pill.hoverPrivacyH / 2
            spacing: 20 * pill.s

            Workspaces {
                id: ws
                anchors.verticalCenter: parent.verticalCenter
                width: implicitWidth
                screenName: pill.screenName
                s: pill.s
                enabled: hover.live
                onHoverIndexChanged: if (hoverIndex >= 0) {
                    pill.soulTarget = "ws";
                    pill.soulWsIndex = hoverIndex;
                }
            }

            Rectangle {
                anchors.verticalCenter: parent.verticalCenter
                width: 1
                height: 22 * pill.s
                color: Ui.flat ? "transparent" : Theme.hair
            }

            Item {
                anchors.verticalCenter: parent.verticalCenter
                width: hoverClock.implicitWidth
                height: hoverClock.implicitHeight

                Column {
                    id: hoverClock
                    anchors.centerIn: parent
                    spacing: 2 * pill.s
                    /** Léger agrandissement au survol, même retour que les
                     *  tuiles de la carte wifi — rien dans le hoverRow ne
                     *  réagissait au survol jusqu'ici, seul le curseur
                     *  changeait de forme. */
                    scale: clockArea.containsMouse ? 1.05 : 1
                    Behavior on scale { NumberAnimation { duration: Motion.fast; easing.type: Motion.easeStandard } }
                    Text {
                        anchors.horizontalCenter: parent.horizontalCenter
                        text: clock.hhmm
                        color: Theme.cream
                        font.family: Theme.font
                        font.pixelSize: 18 * pill.s
                        font.weight: Font.DemiBold
                        font.features: { "tnum": 1 }
                    }
                    Text {
                        anchors.horizontalCenter: parent.horizontalCenter
                        text: clock.date + pill.xferSuffix
                        color: Theme.dim
                        font.family: Theme.font
                        font.pixelSize: 8.5 * pill.s
                        font.weight: Font.Medium
                        font.capitalization: Font.AllUppercase
                        font.letterSpacing: 1.6 * pill.s
                    }
                }

                MouseArea {
                    id: clockArea
                    anchors.centerIn: parent
                    width: hoverClock.implicitWidth + 22 * pill.s
                    height: hoverClock.implicitHeight + 10 * pill.s
                    hoverEnabled: true
                    enabled: hover.live
                    cursorShape: Qt.PointingHandCursor
                    onClicked: pill.requestSurface("calendar")
                }
            }

            Rectangle {
                anchors.verticalCenter: parent.verticalCenter
                width: 1
                height: 22 * pill.s
                color: Ui.flat ? "transparent" : Theme.hair
            }

            Row {
                id: statusRow
                anchors.verticalCenter: parent.verticalCenter
                spacing: 12 * pill.s

                /** Bande et Bande minimale : wifi, Bluetooth et batterie comme dans la barre de ukishima —
                 *  trois pictos dont chacun ouvre sa surface (Wi-Fi, Bluetooth, Batterie) ; clic droit =
                 *  activer / couper. Hors Bande, la bulle ronde du wifi et sa carte restent comme avant. */
                Row {
                    id: stripStatus
                    anchors.verticalCenter: parent.verticalCenter
                    visible: pill.stripBar && (pill.wifiDev !== null || pill.btAdapter !== null || Battery.present)
                    spacing: 12 * pill.s

                    Item {
                        id: wifiIcon
                        anchors.verticalCenter: parent.verticalCenter
                        visible: pill.wifiDev !== null
                        width: 15 * pill.s
                        height: 15 * pill.s
                        WifiGlyph {
                            anchors.centerIn: parent
                            s: pill.s
                            level: pill.wifiLevel
                            on: pill.wifiOn
                            stroke: 1.7
                        }
                        MouseArea {
                            id: wifiArea
                            anchors.fill: parent
                            anchors.margins: -6 * pill.s
                            hoverEnabled: true
                            enabled: hover.live
                            acceptedButtons: Qt.LeftButton | Qt.RightButton
                            cursorShape: Qt.PointingHandCursor
                            onClicked: (e) => {
                                if (e.button === Qt.RightButton) {
                                    if (typeof Networking !== "undefined" && Networking)
                                        Networking.wifiEnabled = !Networking.wifiEnabled;
                                    return;
                                }
                                pill.requestSurface("wifi");
                            }
                            onContainsMouseChanged: if (containsMouse) pill.soulTarget = "wifi"
                        }
                    }

                    Item {
                        id: btIcon
                        anchors.verticalCenter: parent.verticalCenter
                        visible: pill.btAdapter !== null
                        width: 15 * pill.s
                        height: 15 * pill.s
                        GlyphIcon {
                            anchors.fill: parent
                            name: pill.btOn ? "bluetooth" : "bluetooth-off"
                            color: btArea.containsMouse ? Theme.cream
                                : (pill.btOn ? Theme.iconDim : Qt.alpha(Theme.iconDim, 0.4))
                            stroke: 1.7
                        }
                        MouseArea {
                            id: btArea
                            anchors.fill: parent
                            anchors.margins: -6 * pill.s
                            hoverEnabled: true
                            enabled: hover.live
                            acceptedButtons: Qt.LeftButton | Qt.RightButton
                            cursorShape: Qt.PointingHandCursor
                            onClicked: (e) => {
                                if (e.button === Qt.RightButton) {
                                    if (pill.btAdapter)
                                        pill.btAdapter.enabled = !pill.btAdapter.enabled;
                                    return;
                                }
                                pill.requestSurface("bt");
                            }
                            onContainsMouseChanged: if (containsMouse) pill.soulTarget = "bt"
                        }
                    }

                    Item {
                        id: batteryIcon
                        anchors.verticalCenter: parent.verticalCenter
                        visible: Battery.present
                        width: battPct.width
                        height: 17 * pill.s
                        BatteryGlyph {
                            id: battPct
                            s: pill.s * 1.15
                            anchors.centerIn: parent
                        }
                        MouseArea {
                            id: batteryArea
                            anchors.fill: parent
                            anchors.margins: -6 * pill.s
                            hoverEnabled: true
                            enabled: hover.live
                            cursorShape: Qt.PointingHandCursor
                            onClicked: pill.requestSurface("battery")
                            onContainsMouseChanged: if (containsMouse) pill.soulTarget = "battery"
                        }
                    }
                }

                Item {
                    id: weatherGlance
                    anchors.verticalCenter: parent.verticalCenter
                    visible: Weather.ready
                    width: weatherRow.implicitWidth
                    height: weatherRow.implicitHeight

                    Row {
                        id: weatherRow
                        anchors.centerIn: parent
                        spacing: 5 * pill.s
                        /** Même léger agrandissement au survol que hoverClock
                         *  et les tuiles de la carte wifi. */
                        scale: weatherArea.containsMouse ? 1.05 : 1
                        Behavior on scale { NumberAnimation { duration: Motion.fast; easing.type: Motion.easeStandard } }

                        WeatherIcon {
                            anchors.verticalCenter: parent.verticalCenter
                            width: 16 * pill.s
                            height: 16 * pill.s
                            name: Weather.glyphFor(Weather.codeNow, Weather.isDay)
                            color: Theme.subtle
                            stroke: 1.8
                            live: hover.live
                        }

                        Text {
                            anchors.verticalCenter: parent.verticalCenter
                            text: Weather.tempText(Weather.tempNow)
                            color: Theme.subtle
                            font.family: Theme.font
                            font.pixelSize: 12.5 * pill.s
                            font.weight: Font.Medium
                            font.features: { "tnum": 1 }
                        }
                    }

                    MouseArea {
                        id: weatherArea
                        anchors.centerIn: parent
                        width: weatherRow.implicitWidth + 12 * pill.s
                        height: weatherRow.implicitHeight + 8 * pill.s
                        hoverEnabled: true
                        enabled: hover.live
                        cursorShape: Qt.PointingHandCursor
                        onClicked: pill.requestSurface("weather")
                    }
                }

                /** Cloche notifications : même gabarit que weatherGlance,
                 *  visible dès qu'il y a quelque chose à montrer — des
                 *  notifications (compte ou non lues) OU "Ne pas déranger"
                 *  actif. Sert aussi de bouton DND (clic droit) plutôt que
                 *  d'ajouter une deuxième icône rien que pour ça : la cloche
                 *  elle-même se barre et change de teinte pendant que DND est
                 *  actif, donc l'état reste visible même sans notification.
                 *  Clic gauche ouvre le centre de notifications comme avant. */
                Item {
                    id: notifGlance
                    anchors.verticalCenter: parent.verticalCenter
                    visible: true
                    width: 16 * pill.s
                    height: 16 * pill.s

                    GlyphIcon {
                        anchors.fill: parent
                        name: Flags.dnd ? "dnd" : "bell"
                        color: Flags.dnd ? Theme.vermLit : (notifBellArea.containsMouse ? Theme.cream : Theme.subtle)
                        stroke: 1.8
                    }

                    Rectangle {
                        anchors.top: parent.top
                        anchors.right: parent.right
                        anchors.topMargin: -1 * pill.s
                        anchors.rightMargin: -1 * pill.s
                        visible: !Flags.dnd && Notifs.unread > 0
                        width: 6 * pill.s
                        height: 6 * pill.s
                        radius: width / 2
                        color: Theme.vermLit
                    }

                    MouseArea {
                        id: notifBellArea
                        anchors.fill: parent
                        anchors.margins: -6 * pill.s
                        hoverEnabled: true
                        enabled: hover.live
                        acceptedButtons: Qt.LeftButton | Qt.RightButton
                        cursorShape: Qt.PointingHandCursor
                        onClicked: (e) => {
                            if (e.button === Qt.RightButton) {
                                Flags.dnd = !Flags.dnd;
                                return;
                            }
                            pill.requestSurface("notif");
                        }
                    }

                    Tooltip {
                        s: pill.s
                        placement: "below"
                        title: Flags.dnd ? "Ne pas déranger actif · clic droit pour désactiver" : "Notifications · clic droit : ne pas déranger"
                        show: notifBellArea.containsMouse
                    }
                }

            }

            /** Historique/file Jellyfin : accessible même sans transfert en
             *  cours (la bulle, elle, disparaît quand tout est envoyé).
             *  Visible seulement s'il y a un historique à consulter. */
            Item {
                id: jellyHistGlance
                anchors.verticalCenter: parent.verticalCenter
                visible: pill.showJellyGlance && Jellysync.history.length > 0
                width: 16 * pill.s
                height: 16 * pill.s

                GlyphIcon {
                    anchors.fill: parent
                    name: "ethernet"
                    color: jellyHistArea.containsMouse ? Theme.cream : Theme.subtle
                    stroke: 1.8
                }
                MouseArea {
                    id: jellyHistArea
                    anchors.fill: parent
                    anchors.margins: -6 * pill.s
                    hoverEnabled: true
                    enabled: hover.live
                    cursorShape: Qt.PointingHandCursor
                    onClicked: { pill.jellyHistTab = "history"; pill.requestSurface("jellyhist"); }
                }
            }
        }
    }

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
    SurfaceLoader { id: ldOverview; host: pill; file: "OverviewSurface"; isOpen: pill.overviewOpen; closeSignal: false }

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
                font.pixelSize: 8.5 * pill.s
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


    /** Progression discrète des transferts : une fine ligne (ondulée en Material) sur le bord bas de l'île au repos / au survol. */
    ProgressLine {
        id: xferLine
        z: 55
        readonly property bool on: Flags.xferIsland && Activity.count > 0 && Activity.allProgress >= 0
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
