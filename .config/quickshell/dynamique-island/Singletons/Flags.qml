pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io

/**
 * Shared session flags persisted to a small JSON file and watched for external
 * change, so every Pill daemon (pill, lock) reads and writes the same
 * Do-Not-Disturb and Keep-Awake state live without a second notification server
 * or idle inhibitor. Toggling in one surface updates the others on the next file
 * event, and the state survives a daemon restart.
 */
Singleton {
    id: root

    /** Émis après chaque enregistrement de flags.json (pas au chargement initial) :
     *  la fenêtre Réglages s'en sert pour son « Enregistré ». */
    signal saved()
    property bool settledSave: false

    /** Écran du portable : tout autre écran réel est « externe » (les écrans virtuels de test HEADLESS-n ne comptent pas). */
    readonly property string laptopScreen: "eDP-1"
    function isExternal(name) { return !!name && name !== root.laptopScreen && name.indexOf("HEADLESS") !== 0; }
    /** Échelle, marge du haut de l'île pour CET écran (profil externe, sinon réglages du portable) ; les secondes sont les mêmes partout. */
    function scaleFor(name) { return (root.isExternal(name) && root.extUiScale > 0) ? root.extUiScale : root.uiScale; }
    function gapFor(name) { return (root.isExternal(name) && root.extTopGap >= 0) ? root.extTopGap : root.topGap; }
    function clockSecondsFor(name) { return root.clockSeconds; }
    Timer { running: true; interval: 4000; onTriggered: root.settledSave = true }

    property alias dnd: adapter.dnd
    property alias dndMute: adapter.dndMute
    property alias keepAwake: adapter.keepAwake
    property alias time12h: adapter.time12h
    property alias clockSeconds: adapter.clockSeconds
    property alias mainDisplay: adapter.mainDisplay
    /** Dynamic V2 : la face par défaut. « Épuré » (minimal) et « Barre fine » (stripmin) restent ; les anciennes valeurs (complet, barre, classic, system…) retombent ici. */
    readonly property bool dynamicV2: adapter.mainDisplay !== "minimal" && adapter.mainDisplay !== "stripmin"
    property alias uiStyle: adapter.uiStyle
    property alias tintSurfaces: adapter.tintSurfaces
    property alias glassEffect: adapter.glassEffect
    property alias opaqueIsland: adapter.opaqueIsland
    property alias opaqueDock: adapter.opaqueDock
    property alias opaqueLeft: adapter.opaqueLeft
    property alias opaqueRight: adapter.opaqueRight
    property alias islandMatugen: adapter.islandMatugen
    property alias powerOffDelay: adapter.powerOffDelay
    property alias multiTap: adapter.multiTap
    property alias multiTapWindow: adapter.multiTapWindow
    property alias customTaps: adapter.customTaps
    property alias homepageOpacity: adapter.homepageOpacity
    property alias homepageLook: adapter.homepageLook
    property alias homepageHidden: adapter.homepageHidden
    property alias homepagePanel: adapter.homepagePanel
    property alias homepagePanelScale: adapter.homepagePanelScale
    property alias homepagePanelMode: adapter.homepagePanelMode
    property alias homepagePanelStart: adapter.homepagePanelStart
    property alias homepageSort: adapter.homepageSort
    property alias homepageFav: adapter.homepageFav
    property alias homepageBrowser2: adapter.homepageBrowser2
    property alias homepagePinned: adapter.homepagePinned
    property alias homepagePinEmptyOnly: adapter.homepagePinEmptyOnly
    property alias homepagePinX: adapter.homepagePinX
    property alias homepagePinY: adapter.homepagePinY
    property alias downloadsOn: adapter.downloadsOn
    property alias dlPanel: adapter.dlPanel
    property alias torrentsOn: adapter.torrentsOn
    property alias netSpeedOn: adapter.netSpeedOn
    property alias stripNetSpeed: adapter.stripNetSpeed
    property alias jellyWatch: adapter.jellyWatch
    property alias hiddenTray: adapter.hiddenTray
    property alias materialDepth: adapter.materialDepth
    property alias categoryColors: adapter.categoryColors
    property alias deepBlack: adapter.deepBlack
    property alias notifSec: adapter.notifSec
    property alias notifCritical: adapter.notifCritical
    property alias notifSmart: adapter.notifSmart
    property alias notifFoldGroups: adapter.notifFoldGroups
    property alias ccBlocks: adapter.ccBlocks
    property alias ccCalendar: adapter.ccCalendar
    property alias ccSimpleContent: adapter.ccSimpleContent
    property alias xferIsland: adapter.xferIsland
    property alias xferHideWithIsland: adapter.xferHideWithIsland
    property alias notifDedup: adapter.notifDedup
    property alias notifAutoRead: adapter.notifAutoRead
    property alias dndSched: adapter.dndSched
    property alias dndFrom: adapter.dndFrom
    property alias dndTo: adapter.dndTo
    property alias frozenPalette: adapter.frozenPalette
    property alias tintAmount: adapter.tintAmount
    property alias notifPrivate: adapter.notifPrivate
    property alias tileOrder: adapter.tileOrder
    property alias tileHidden: adapter.tileHidden
    property alias tileCols: adapter.tileCols
    property alias ccCols: adapter.ccCols
    property alias ccLayout: adapter.ccLayout
    property alias ccSide: adapter.ccSide
    property alias reglagesW: adapter.reglagesW
    property alias reglagesH: adapter.reglagesH
    property alias ccPillSliders: adapter.ccPillSliders
    property alias ccVer: adapter.ccVer
    property alias ccHidden: adapter.ccHidden
    property alias protonCountry: adapter.protonCountry
    property alias protonWanted: adapter.protonWanted
    property alias protonMode: adapter.protonMode
    property alias protonAutoLoad: adapter.protonAutoLoad
    property alias protonAutoReconnect: adapter.protonAutoReconnect
    property alias vpnAutoUntrusted: adapter.vpnAutoUntrusted
    property alias vpnTrusted: adapter.vpnTrusted
    /** Archiver : fermer la fenêtre dès que l'archive est créée. */
    property alias archiveAutoClose: adapter.archiveAutoClose
    /** Glyphes japonais retirés de l'interface (réglage supprimé). */
    property alias paletteMode: adapter.paletteMode
    property alias wallpaperDir: adapter.wallpaperDir
    property alias wallpaperFit: adapter.wallpaperFit
    property alias randomScope: adapter.randomScope
    property alias wallpaperOpenNewest: adapter.wallpaperOpenNewest
    /** Fonds clairs exclus du tirage au hasard : "jamais", "jour" (10 h–20 h, défaut) ou "toujours". */
    property alias wallpaperDarkMode: adapter.wallpaperDarkMode
    /** Sauvegarde automatique Obsidian → SanDisk (minutes, 0 = jamais) ; lue aussi par backup-obsidian.sh --auto. */
    property alias obsidianAutoMin: adapter.obsidianAutoMin
    /** Style de palette matugen (type de schéma Material) ; lu aussi par wallcolors.py et wal-matugen.sh. */
    property alias matugenScheme: adapter.matugenScheme
    /** Espaces de travail de l'île : style ("numbers" chiffres, "dots" points, "kanji"), espaces vides affichés, traînée de pas, une nuance par espace, jauge de fenêtres. */
    property alias wsStyle: adapter.wsStyle
    property alias wsShowEmpty: adapter.wsShowEmpty
    property alias wsColorful: adapter.wsColorful
    property alias wsFill: adapter.wsFill
    /** Animation au changement d'espace : "slide" (l'anneau glisse), "walk" (pas japonais), "none". */
    property alias wsAnim: adapter.wsAnim
    /** Bord de l'écran où se place l'île : "top" (défaut) ou "bottom". */
    property alias islandEdge: adapter.islandEdge
    /** Au survol de la Bande pendant une lecture, la carte qui s'ouvre : "media" (carte lecture) ou "none". */
    property alias expandTo: adapter.expandTo
    /** Transition au changement de fond d'écran : effet (random, iris, persiennes, mosaique, diagonale, zoom, none) et vitesse. */
    property alias wallTransition: adapter.wallTransition
    property alias wallSpeed: adapter.wallSpeed
    /** Effets du bureau : coins d'écran arrondis, fond qui glisse au changement de bureau,
     *  accent tiré de la pochette du morceau en cours. */
    property alias screenCorners: adapter.screenCorners
    property alias wallParallax: adapter.wallParallax
    property alias albumAccent: adapter.albumAccent
    /** Fenêtres masquées avec Mod : prévenir dans l'île (hiddenNotify), et rappeler 3 s au retour sur leur espace si masquées depuis plus de hiddenRemindMin minutes. */
    property alias hiddenNotify: adapter.hiddenNotify
    property alias hiddenRemindMin: adapter.hiddenRemindMin
    property alias uiScale: adapter.uiScale
    /** Profil « écran externe » (Réglages › Bureau) : réglages propres à tout écran autre que celui du portable, pour l'île ET le verrouillage.
     *  extUiScale 0 et extTopGap -1 = « comme le portable » ; */
    property alias extUiScale: adapter.extUiScale
    property alias extTopGap: adapter.extTopGap
    property alias reduceMotion: adapter.reduceMotion
    property alias cursorSize: adapter.cursorSize
    property alias cursorTheme: adapter.cursorTheme
    property alias cursorThemeGlass: adapter.cursorThemeGlass
    property alias activeMode: adapter.activeMode
    property alias islandScreen: adapter.islandScreen
    property alias islandMotion: adapter.islandMotion
    property alias islandEasing: adapter.islandEasing
    property alias presentationAuto: adapter.presentationAuto
    property alias manualHue: adapter.manualHue
    property alias manualSat: adapter.manualSat
    property alias pillOpacity: adapter.pillOpacity
    /** Clarté du verre liquide : "lisible" | "equilibre" | "vitre" (Ui.setClarity). */
    property alias glassClarity: adapter.glassClarity
    property alias autoHide: adapter.autoHide
    property alias netAutoHide: adapter.netAutoHide
    property alias netHoverOnly: adapter.netHoverOnly
    property alias netAvoidWindows: adapter.netAvoidWindows
    property alias homelabAuto: adapter.homelabAuto
    property alias homelabAutoDays: adapter.homelabAutoDays
    property alias jellyHoverOnly: adapter.jellyHoverOnly
    property alias stripHoverMedia: adapter.stripHoverMedia
    property alias bottomDock: adapter.bottomDock
    /** Boutons du dock du bas, dans l'ordre (clés séparées par des virgules) ; une clé absente = bouton masqué. */
    property alias dockLayout: adapter.dockLayout
    /** Dock : ouverture au survol du bord bas (sinon seulement au raccourci), délai de fermeture (ms), caché en plein écran, lanceurs perso (JSON). */
    property alias dockOpenOnHover: adapter.dockOpenOnHover
    property alias dockCloseDelay: adapter.dockCloseDelay
    /** Taille du dock en % (85 = défaut) et taille relative sur l'écran du portable (130 % : à pixels égaux, l'écran intégré est plus petit à l'œil). */
    property alias dockScale: adapter.dockScale
    property alias dockInternalScale: adapter.dockInternalScale
    property alias dockHideFullscreen: adapter.dockHideFullscreen
    property alias dockCustom: adapter.dockCustom
    /** Réglages retenus par écran externe (JSON) : { "<nom>:<modèle>": { pos: "left|right|above", hz: 144, vrr: true } }, réappliqués à chaque branchement. */
    property alias displayPrefs: adapter.displayPrefs
    property alias displayProfiles: adapter.displayProfiles
    property alias displayFx: adapter.displayFx
    /** Zoom / dézoom de l'écran externe au changement de disposition ou au branchement (ScreenZoom.qml). */
    property alias displayZoom: adapter.displayZoom
    /** Style de cette animation : "zoom" | "apparition" | "fondu" | "glisse" | "allumage". */
    property alias displayZoomStyle: adapter.displayZoomStyle
    /** Vitesse des animations de changement d'écran (zoom et carte de transition) : "lent" | "normal" | "rapide". */
    property alias displaySpeed: adapter.displaySpeed
    readonly property real displaySpeedMult: displaySpeed === "lent" ? 1.7 : (displaySpeed === "rapide" ? 0.6 : 1)
    property alias captureCorner: adapter.captureCorner
    property alias dockPinned: adapter.dockPinned
    property alias soundPinned: adapter.soundPinned
    property alias capturePinned: adapter.capturePinned
    /** Captures (plus de page Réglages : valeurs modifiables dans flags.json) : habillage « beau » des fenêtres, curseur, durée de l'aperçu, outil de départ de l'annotation. */
    property alias shotBeautify: adapter.shotBeautify
    property alias shotCursor: adapter.shotCursor
    property alias shotPreviewSec: adapter.shotPreviewSec
    property alias clipSecretSec: adapter.clipSecretSec
    property alias shotTool: adapter.shotTool
    property alias topGap: adapter.topGap
    property alias appGap: adapter.appGap
    property alias recordCountdown: adapter.recordCountdown
    property alias recordDir: adapter.recordDir
    property alias recordFps: adapter.recordFps
    property alias recordQuality: adapter.recordQuality
    property alias recordCursor: adapter.recordCursor
    property alias recordMic: adapter.recordMic
    property alias recordDesktop: adapter.recordDesktop
    property alias recordClearedBefore: adapter.recordClearedBefore
    property alias recordLastRegion: adapter.recordLastRegion
    property alias recordMaxMin: adapter.recordMaxMin
    property alias recordFrame: adapter.recordFrame
    property alias recordSounds: adapter.recordSounds
    property alias weatherCity: adapter.weatherCity
    property alias rainCities: adapter.rainCities
    property alias rainAlerts: adapter.rainAlerts
    property alias rainFx: adapter.rainFx
    property alias rainFxSec: adapter.rainFxSec
    property alias rainFxDensity: adapter.rainFxDensity
    property alias rainFxOpacity: adapter.rainFxOpacity
    property alias rainFxWind: adapter.rainFxWind
    property alias weatherTempUnit: adapter.weatherTempUnit
    property alias weatherWindUnit: adapter.weatherWindUnit
    property alias weatherShowFeelsLike: adapter.weatherShowFeelsLike
    property alias weatherShowHumidity: adapter.weatherShowHumidity
    property alias weatherShowWind: adapter.weatherShowWind
    property alias weatherHours: adapter.weatherHours
    property alias weatherThunderFx: adapter.weatherThunderFx
    property alias weatherSnowFx: adapter.weatherSnowFx
    property alias weatherSnowOpacity: adapter.weatherSnowOpacity
    property alias weatherRainAlertMin: adapter.weatherRainAlertMin
    property alias weatherSnowSec: adapter.weatherSnowSec
    property alias weatherFogFx: adapter.weatherFogFx
    property alias weatherFogSec: adapter.weatherFogSec
    property alias weatherFogOpacity: adapter.weatherFogOpacity
    property alias weatherThunderSec: adapter.weatherThunderSec
    property alias weatherThunderStrength: adapter.weatherThunderStrength
    property alias weatherIconAnim: adapter.weatherIconAnim
    property alias weatherSnowDensity: adapter.weatherSnowDensity
    property alias weatherSnowWind: adapter.weatherSnowWind
    property alias weatherFxAllCities: adapter.weatherFxAllCities
    property alias weatherFollowMe: adapter.weatherFollowMe
    property alias soundMaxVolume: adapter.soundMaxVolume
    /** Indicateur de volume, micro et luminosité : « vertical » (curseur à gauche) ou « ile » (capsule du haut), dans les deux styles. */
    property alias osdPlace: adapter.osdPlace
    /** Volumes par appli dépliés (carte wifi et OSD du volume). */
    property alias appVolOpen: adapter.appVolOpen
    property alias soundLevel: adapter.soundLevel
    /** Bruits d'ambiance (Ambiance.qml) : volume 0..1 et dernier son lancé. */
    property alias ambVolume: adapter.ambVolume
    /** Message dans l'île au branchement d'un chargeur, d'un casque ou d'un périphérique USB (PlugWatch.qml). */
    property alias plugReact: adapter.plugReact
    /** Averses de saison (Season.qml) et heure de la dernière, pour ne pas les répéter à chaque redémarrage de l'île. */
    property alias seasonFx: adapter.seasonFx
    /** Mascotte de l'île quand je ne fais rien (MascotWatch.qml, components/Mascot.qml). */
    property alias mascot: adapter.mascot
    property alias seasonLast: adapter.seasonLast
    property alias ambLast: adapter.ambLast
    property alias soundNotif: adapter.soundNotif
    property alias soundCapture: adapter.soundCapture
    property alias soundPower: adapter.soundPower
    property alias soundVolume: adapter.soundVolume
    property alias nightLightMode: adapter.nightLightMode
    property alias nightLightTemp: adapter.nightLightTemp
    property alias nightLightOnMin: adapter.nightLightOnMin
    property alias nightLightOffMin: adapter.nightLightOffMin
    property alias nightLightOverride: adapter.nightLightOverride
    property alias nightLightOverrideUntil: adapter.nightLightOverrideUntil
    property alias memorySaver: adapter.memorySaver
    property alias unloadSec: adapter.unloadSec
    property alias scratchPreload: adapter.scratchPreload
    property alias scratchApps: adapter.scratchApps
    property alias scratchIdleApps: adapter.scratchIdleApps
    property alias scratchIdleMin: adapter.scratchIdleMin
    property alias scratchBadge: adapter.scratchBadge
    property alias schoolZone: adapter.schoolZone

    FileView {
        id: file
        path: (Quickshell.env("XDG_STATE_HOME") || (Quickshell.env("HOME") + "/.local/state")) + "/dynamique-island/flags.json"
        blockLoading: true
        watchChanges: true
        printErrors: false

        onFileChanged: reload()
        onAdapterUpdated: { writeAdapter(); if (root.settledSave) root.saved(); }
        onLoadFailed: function(error) {
            if (error === FileViewError.FileNotFound)
                writeAdapter();
        }

        JsonAdapter {
            id: adapter
            property bool dnd: false
            property bool dndMute: true
            property bool keepAwake: false
            property bool time12h: false
            property bool clockSeconds: false
            /** Face au repos : "dynamicv2" (pilule heure ; survol = carte ; clic = centre de contrôle), "minimal" (épuré) ou "stripmin" (barre fine). */
            property string mainDisplay: "dynamicv2"
            /** Style d'interface : "material" (surfaces unies) ou "classic" (verre, dégradés, liserés). */
            property string uiStyle: "material"
            /** Surfaces de l'île teintées par l'accent matugen (palette dynamique) ; intensité en % (100 = réglage par défaut). */
            property bool tintSurfaces: true
            /** Verre liquide (style par défaut) : flou, reflets et dégradés ; coupé = surfaces unies mais la transparence reste. */
            property bool glassEffect: true
            /** Verre liquide : fond plein (sans transparence) pour l'île, le dock central, le dock gauche et le dock droit. */
            property bool opaqueIsland: false
            property bool opaqueDock: false
            property bool opaqueLeft: false
            property bool opaqueRight: false
            /** Couleurs matugen (fond d'écran) pour l'île Pilule / Hub ; coupé = palette d'origine fixe. */
            property bool islandMatugen: true
            /** Super+Échap : action de 1, 2 et 3 appuis rapides (menu | lock | sleep | reboot | off | none) et délai avant l'extinction (s). */
            property int powerOffDelay: 5
            /** Raccourcis multi-appuis : JSON {id: [action 1 appui, 2 appuis, 3 appuis]} ; vide = actions d'origine. */
            property string multiTap: ""
            property int multiTapWindow: 450
            /** Raccourcis multi-appuis ajoutés : JSON [{id: "c1", mods: "SUPER + ALT", key: "G"}] ; actions dans multiTap[id]. */
            property string customTaps: "[]"
            /** Accueil des Réglages : pages épinglées et pages récentes (JSON, ids de sections). */
            /** Suivi des téléchargements du navigateur dans l'île (bulle + notification). */
            property bool downloadsOn: true
            /** Barre fine : les téléchargements (et torrents) vont dans un panneau du bord gauche au lieu d'une bulle de la barre. */
            property bool dlPanel: true
            /** Suivi des torrents qBittorrent dans l'île (bulle + pile d'activités) : interroge l'API Web locale toutes les 2 s. */
            property bool torrentsOn: true
            /** Bulle du débit Internet ↓/↑ (coin haut droit) et sa carte VPN : lit les compteurs de l'interface réseau chaque seconde. */
            property bool netSpeedOn: true
            /** Barre (encoche) : débit ↓/↑ soudé au côté droit de l'encoche. Coupé par défaut. */
            property bool stripNetSpeed: false
            /** Bulle « qui regarde quoi » : interroge l'API Jellyfin (/Sessions) toutes les 10 s. */
            property bool jellyWatch: true
            /** Réglages : affiche aussi les groupes rares (marqués « avancé »). */
            /** Plateau des fenêtres masquées (Mod+D) dans l'île : icônes cliquables pour les restaurer. */
            property bool hiddenTray: true
            /** Material : intensité du voile tonal des cartes et contrôles (0 léger, 1 normal, 2 marqué). */
            property int materialDepth: 1
            /** Réglages (Material) : une teinte par catégorie dans la barre latérale ; coupé : tout à l'accent matugen. */
            property bool categoryColors: true
            /** Réglages : habillage épuré (carte de profil, liste sans pastilles, transitions de page fluides) ; coupé : ancien aspect. */
            /** Material : fond d'un noir profond (surfaces quasi noires, cartes à peine plus claires) au lieu des gris teintés de l'accent. */
            property bool deepBlack: true
            /** Notifications : durée d'affichage du toast (s), les critiques passent-elles malgré Ne pas déranger, et Ne pas déranger programmé. */
            property int notifSec: 5
            property bool notifCritical: true
            /** Notifications : priorité automatique (messages et alertes en haut, mises à jour et téléchargements sans toast), fusion des doublons d'un même incident, lecture automatique à l'ouverture de l'appli, durée du journal (jours). */
            property bool notifSmart: true
            /** Notifications : applis repliées par défaut (une ligne par appli : nom, nombre, dernier message ; un clic déplie). */
            property bool notifFoldGroups: true
            /** Transferts (téléchargement, torrent, copie, extraction) : texte seul avec une fine ligne de progression, sans pilule ; coupé = ancienne pilule. */
            /** Progression discrète (ligne et minutes restantes) dans l'île au repos pendant un transfert. */
            property bool xferIsland: true
            /** Masquage automatique : les bulles de transfert (Jellysync, torrents, copies) se replient aussi avec l'île. */
            property bool xferHideWithIsland: true
            /** Centre de contrôle (Dynamic V2) : blocs optionnels affichés, liste JSON parmi home, sys, clip, xfer, timer. xfer et timer n'apparaissent que s'il y a un transfert ou un minuteur en cours. */
            property string ccBlocks: "[\"home\",\"sys\",\"clip\",\"xfer\"]"
            /** Dynamic V2 : bloc Calendrier (jour, date, météo, événements) dans le centre de contrôle. */
            property bool ccCalendar: true
            /** Complet : le centre de contrôle montre le contenu de la carte Wi-Fi de Bubble (disposition de Réglages › Centre de contrôle) au lieu de la grille de Dynamic V2. */
            property bool ccSimpleContent: true
            property bool notifDedup: true
            property bool notifAutoRead: true
            property bool dndSched: false
            property string dndFrom: "22:00"
            property string dndTo: "07:00"
            /** Panneau Homepage (bord droit) : aspect (auto = style de l'île, original = ardoise Homepage), opacité du fond (-1 = celle du style), services masqués / favoris (JSON de noms). */
            property real homepageOpacity: -1
            property string homepageLook: "auto"
            property string homepageHidden: "[]"
            /** Panneau latéral : actif, échelle, disposition (detail / compact / liste), onglets affichés, onglet de départ, tri des services, navigateur du clic du milieu. */
            property bool homepagePanel: true
            property real homepagePanelScale: 1
            property string homepagePanelMode: "epure"
            property string homepagePanelStart: "services"
            property string homepageSort: "yaml"
            property string homepageFav: "[]"
            property string homepageBrowser2: "firefox"
            /** Panneau épinglé sur le bureau (déplaçable en glissant l'en-tête, sous les fenêtres) et sa position. */
            property bool homepagePinned: false
            /** Épinglé : n'apparaît que sur un bureau sans aucune fenêtre ouverte (le panneau se masque dès qu'une fenêtre s'ouvre sur ce bureau). */
            property bool homepagePinEmptyOnly: true
            property int homepagePinX: 60
            property int homepagePinY: 120
            /** Instantané JSON des couleurs figées quand matugen est coupé pour l'île. */
            property string frozenPalette: ""
            property int tintAmount: 100
            /** Notifications : contenu masqué (« Nouveau message »). */
            property bool notifPrivate: false
            /** Carte wifi : ordre des tuiles (ids séparés par des virgules),
             *  tuiles masquées, nombre de colonnes (2 ou 3). */
            property string tileOrder: "wifi,bt,energy,dnd,display,mic,presentation,camera"
            property string tileHidden: ""
            property int tileCols: 2
            /** Centre de contrôle : disposition libre de la carte Wi-Fi (éditée dans Réglages ›
             *  Centre de contrôle). la carte suit cette disposition dès qu'elle existe ; ccCols = colonnes
             *  de la grille (4 à 8) ; ccLayout = JSON [{id, x, y, w, h}], vide = disposition par défaut. */
            /** Taille de la fenêtre Réglages au dernier redimensionnement (0 = taille par défaut 980×680). */
            property int reglagesW: 0
            property int reglagesH: 0
            property int ccCols: 6
            property string ccLayout: ""
            /** Centre de contrôle : panneau latéral des notifications, collé à la carte (\"left\" / \"right\" ; vide = dans la grille). */
            property string ccSide: ""
            /** Centre de contrôle : curseurs Écran / Son en grosses pilules sans titre (icône dans la barre ; % et flèche au survol). */
            property bool ccPillSliders: true
            /** Version de la grille : 2 = cases de 28 px (les contrôles gardent la hauteur de la carte d'origine). */
            property int ccVer: 1
            /** Tuiles de « Plus de réglages » retirées de la carte (JSON : liste d'identifiants) ; elles reviennent depuis l'éditeur. */
            property string ccHidden: "[]"
            /** Pays ProtonVPN choisi dans la bulle débit : FR | RO | LU | CH | IS | PA. */
            property string protonCountry: "IS"
            /** Mode de connexion ProtonVPN : p2p | standard | secure (Secure Core). */
            property string protonMode: "p2p"
            /** ProtonVPN voulu (dernier choix : connecté ou coupé) : la
             *  reconnexion automatique ne joue que s'il est voulu. */
            property bool protonWanted: true
            /** Charge (%) du serveur ProtonVPN au-delà de laquelle l'île change toute
             *  seule de serveur, sans couper Internet. 0 = jamais. */
            property int protonAutoLoad: 65
            /** Reconnecter ProtonVPN tout seul s'il est coupé sans demande (Wi-Fi, serveur tombé, coupure depuis un autre outil). */
            property bool protonAutoReconnect: true
            /** ProtonVPN démarre tout seul sur un Wi-Fi inconnu (ni le réseau de la maison, ni un réseau de confiance), même s'il avait été coupé. */
            property bool vpnAutoUntrusted: true
            /** Réseaux Wi-Fi de confiance (liste JSON de SSID) : pas de VPN automatique dessus. */
            property string vpnTrusted: "[]"
            property bool archiveAutoClose: false
            property string paletteMode: "static"
            /** Explicit wallpaper folder override. Empty means autodetect: the dir wallpaper.sh last resolved (dynamique-island-wallpaper-dir state file), then ~/Pictures/Wallpapers. Lives in user state so an in-app update never clobbers a custom folder. */
            property string wallpaperDir: ""
            /** Wallpaper scaling: "no" (center), "crop" (cover), "fit" (contain) or "stretch", driving the strip's Cover/Contain/Stretch/Center control. */
            property string wallpaperFit: "crop"
            /** Super+B random target: "all" repaints every monitor, "cursor" only the one under the pointer. */
            property string randomScope: "all"
            /** Le sélecteur (Super + W) s'ouvre sur le fond le plus récent (début de la liste) au lieu de se centrer sur le fond affiché. */
            property bool wallpaperOpenNewest: true
            property string wallpaperDarkMode: "jour"
            // Fréquence de la sauvegarde automatique Obsidian, en minutes (0 = désactivée).
            property int obsidianAutoMin: 120
            // Type de schéma matugen : scheme-tonal-spot (défaut matugen), scheme-vibrant, etc.
            property string matugenScheme: "scheme-tonal-spot"
            // Espaces de travail : chiffres par défaut (avant : points).
            property string wsStyle: "numbers"
            property bool wsShowEmpty: false
            property bool wsColorful: true
            property bool wsFill: true
            property string wsAnim: "slide"
            property string islandEdge: "top"
            property string expandTo: "media"
            property string wallTransition: "random"
            property string wallSpeed: "normal"
            property bool screenCorners: true
            property bool wallParallax: true
            property bool albumAccent: true
            property bool hiddenNotify: true
            property int hiddenRemindMin: 10
            // Vitesse des animations de l'île : "lente" | "normale" | "rapide"
            // (reduceMotion, plus fort, l'emporte).
            property string islandMotion: "normale"
            // Type de mouvement de l'île : "doux" | "rebond" | "vif".
            property string islandEasing: "doux"
            // Mode présentation automatique pendant un partage d'écran.
            property bool presentationAuto: true
            property real uiScale: 1.0
            property real extUiScale: 0
            property real extTopGap: -1
            property bool reduceMotion: false
            property int cursorSize: 40
            property string cursorTheme: ""
            property string cursorThemeGlass: ""
            property string activeMode: ""
            property string islandScreen: ""
            property int manualHue: 30
            property real manualSat: 0.5
            property real pillOpacity: 1.0
            property string glassClarity: "equilibre"
            /** Masquage automatique : désactivé par défaut (Complet et Bubble restent affichés) ; à activer dans Réglages › Apparence › Comportement, ou avec la Barre fine. */
            property bool autoHide: false
            /** Débit Internet : faux = reste affiché même quand l'île se replie (masquage automatique) ; vrai = se replie avec elle. */
            property bool netAutoHide: false
            /** Débit Internet discret : un petit point coloré au repos ; les chiffres n'apparaissent que si le trafic est notable ou au survol. */
            /** Débit Internet : invisible au repos, la capsule n'apparaît qu'au survol (ou si Proton VPN a un problème). */
            property bool netHoverOnly: true
            /** Débit Internet : s'efface et laisse passer les clics quand une fenêtre se trouve dessous (boutons d'extensions et menu du navigateur). */
            property bool netAvoidWindows: true
            /** Homelab : mise à jour automatique des serveurs (sans Docker) quand la dernière date de plus de `homelabAutoDays` jours, l'île étant sur le réseau de la maison. */
            property bool homelabAuto: false
            property int homelabAutoDays: 7
            /** Jellysync (capsule en haut à gauche) : invisible au repos, n'apparaît qu'au survol — tant qu'un envoi est actif (ou en échec), quel que soit l'état de l'île (heure, repliée…). */
            property bool jellyHoverOnly: true
            /** Barre fine + lecture en cours : le survol ouvre directement la carte lecture. Non (défaut) : le survol montre la pastille avec le logo de l'appli, et le clic ouvre la lecture. */
            property bool stripHoverMedia: false
            /** Barre fine : dock du bas (veille, arrêt, œil nuit/présentation), réduit à un petit contour au bord bas. */
            property bool bottomDock: true
            property bool dockOpenOnHover: true
            property int dockCloseDelay: 250
            property int dockScale: 85
            property int dockInternalScale: 130
            property bool dockHideFullscreen: true
            property string dockCustom: "[]"
            property string displayPrefs: "{}"
            property string displayProfiles: "[]"
            property bool displayFx: true
            property bool displayZoom: true
            property string displayZoomStyle: "zoom"
            property string displaySpeed: "normal"
            property string dockLayout: "moon,power,tray,maj,more,terminal,clipboard,capture"
            /** Barre fine : coin du bas à droite avec capture d'écran et enregistrement vidéo. */
            property bool captureCorner: true
            /** Docks affichés en permanence (masquage automatique coupé) : central, son, capture. */
            property bool dockPinned: false
            property bool soundPinned: false
            property bool capturePinned: false
            /** Capture de fenêtre : coins arrondis transparents + ombre douce (island-shot.sh post). */
            property bool shotBeautify: true
            /** Inclure le curseur dans les captures. */
            property bool shotCursor: false
            /** Secondes d'affichage de l'aperçu après une capture (gelé au survol). */
            property int shotPreviewSec: 6
            property int clipSecretSec: 30
            /** Outil de départ de l'annotation (satty) : arrow, rectangle, text, marker, blur, brush… */
            property string shotTool: "arrow"
            /** Top margin as a fraction of the shipped 8px. 0 sits the pill flush to the screen edge. */
            property real topGap: 1.0
            /** Pill-to-window band as a fraction of the shipped 12px. 0 tucks the windows flush under the pill. */
            property real appGap: 1.0
            property int recordCountdown: 5
            property string recordDir: ""
            property int recordFps: 60
            property string recordQuality: "high"
            property bool recordCursor: true
            property bool recordMic: true
            property bool recordDesktop: true
            property real recordClearedBefore: 0
            /** Dernier cadre enregistré (« LxH+X+Y », coordonnées de l'écran) : proposé en « Dernière zone » et reposé dans le sélecteur. */
            property string recordLastRegion: ""
            /** Arrêt automatique de l'enregistrement après N minutes (0 = jamais). */
            property int recordMaxMin: 0
            /** Cadre rouge fin autour de la zone pendant l'enregistrement (dessiné hors de la zone : jamais dans la vidéo). */
            property bool recordFrame: true
            /** Petits sons au début et à la fin de l'enregistrement. */
            property bool recordSounds: true
            property string weatherCity: ""
            property string rainCities: "[]"
            property bool rainAlerts: true
            property bool rainFx: true
            property int rainFxSec: 10
            property real rainFxDensity: 1.0
            property real rainFxOpacity: 1.0
            property int rainFxWind: 8
            property string weatherTempUnit: "C"
            property string weatherWindUnit: "kmh"
            property bool weatherShowFeelsLike: true
            property bool weatherShowHumidity: true
            property bool weatherShowWind: true
            property int weatherHours: 6
            property bool weatherThunderFx: true
            property bool weatherSnowFx: true
            property real weatherSnowOpacity: 0.7
            property int weatherRainAlertMin: 30
            property int weatherSnowSec: 10
            property bool weatherFogFx: true
            property int weatherFogSec: 10
            property real weatherFogOpacity: 0.6
            property int weatherThunderSec: 10
            property real weatherThunderStrength: 0.8
            property bool weatherIconAnim: true
            property real weatherSnowDensity: 1.0
            property int weatherSnowWind: 10
            property bool weatherFxAllCities: true
            property bool weatherFollowMe: true
            property int soundMaxVolume: 100
            property string osdPlace: "vertical"
            property bool appVolOpen: false
            property real soundLevel: 0.6
            property real ambVolume: 0.7
            property bool plugReact: true
            property bool seasonFx: true
            property bool mascot: true
            property real seasonLast: 0
            property string ambLast: "pluie"
            property bool soundNotif: false
            property bool soundCapture: false
            property bool soundPower: false
            property bool soundVolume: false
            property string nightLightMode: "off"
            property int nightLightTemp: 4000
            property int nightLightOnMin: 1260
            property int nightLightOffMin: 450
            /** Bascule manuelle du filtre de nuit : "on" | "off" | "" (aucune). Mémorisée, elle survit aux redémarrages de l'île
             *  et reste valable jusqu'à nightLightOverrideUntil (prochain changement de la programmation, en ms depuis 1970). */
            property string nightLightOverride: ""
            property real nightLightOverrideUntil: 0
            /** Drop closed surfaces after their own idle tier instead of holding them in RAM all session. */
            property bool memorySaver: true
            /** Wallpaper-tier idle in seconds when memorySaver is on; the other tiers scale off it. */
            property real unloadSec: 30
            /** Scratchpads (Réglages › Scratchpad), listes JSON de noms de
             *  scratchpad-comms.sh. Préchargées cachées à l'ouverture de
             *  session (scratchpad-comms.sh preload). */
            /** Réglages par scratchpad (JSON { appli: { size, place, thunar } }) lus aussi par scratchpad-comms.sh à la sortie (Super+M). */
            property string scratchApps: "{}"
            property string scratchPreload: "[\"signal\",\"proton-pass\"]"
            /** Fermées après scratchIdleMin minutes cachées (0 = jamais),
             *  par scratchpad-autohide.py. */
            property string scratchIdleApps: "[\"spotify\",\"localsend\"]"
            property int scratchIdleMin: 0
            /** Point « non lu » sur les icônes Telegram/Signal de l'île. */
            property bool scratchBadge: true
            /** Zone des vacances scolaires du calendrier (A, B ou C). */
            property string schoolZone: "C"
        }
    }
}
