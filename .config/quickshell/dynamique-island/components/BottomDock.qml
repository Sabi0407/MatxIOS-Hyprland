pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Wayland
import Quickshell.Io
import Quickshell.Hyprland
import Quickshell.Services.Pipewire
import Quickshell.Services.SystemTray
import "../Singletons"

/**
 * Dock du bas de la Barre fine : comme l'île du haut, il se réduit à un petit contour au bord bas de l'écran
 * (au centre) et s'ouvre quand la souris le touche. Huit commandes :
 *  - Lune : mode nuit (filtre hyprsunset) ; orange quand il est actif ;
 *  - Alimentation : un clic ouvre cinq actions au-dessus du dock (verrou, veille, session, redémarrer, éteindre ; appui maintenu pour les trois destructives) ;
 *  - Arch : un clic ouvre les mises à jour système (paquets en attente, Mettre à jour, Vérifier) ;
 *  - VPN : cadenas allumé quand ProtonVPN / Home VPN est connecté, pays et débit dans l'info-bulle, clic = Réglages › Réseau › VPN ;
 *  - Homelab : un clic ouvre la grille de services (logo, état en ligne, clic = ouvrir) au-dessus du dock ;
 *  - Le volume, la luminosité et le son par appli sont dans le coin du bas à droite (SoundCorner.qml) ;
 * Désactivé en plein écran. Réglage : Réglages › Île › Comportement › Dock du bas.
 */
PanelWindow {
    id: win

    readonly property bool wanted: Flags.bottomDock
    /** Dynamic V2 : le centre de contrôle porte déjà nuit, veille, alimentation, volume et luminosité, et le VPN est en haut à droite : le dock ne garde que Mises à jour Arch, Homelab et Téléchargements. */
    readonly property bool compact: Flags.dynamicV2 && Flags.mainDisplay !== "stripmin"
    readonly property string home: Quickshell.env("HOME")

    readonly property bool fullscreenHere: {
        var mons = Hyprland.monitors.values;
        for (var i = 0; i < mons.length; i++) {
            if (win.screen && mons[i].name === win.screen.name) {
                var ws = mons[i].activeWorkspace;
                var o = ws ? ws.lastIpcObject : null;
                return o ? !!o.hasfullscreen : false;
            }
        }
        return false;
    }
    // Plein écran : le dock reste caché à la souris, mais le raccourci clavier (Super+Maj+H) l'ouvre quand même.
    readonly property bool enabledDock: wanted && (!fullscreenHere || kbOpen || !Flags.dockHideFullscreen)

    /** Filtre de nuit (hyprsunset) allumé ? */
    readonly property bool nightOn: NightLight.warmNow

    // ── Volume (PipeWire) : relevé dans les profils d'écrans
    readonly property var sink: Pipewire.defaultAudioSink
    PwObjectTracker { objects: win.sink ? [win.sink] : [] }
    readonly property bool hasAudio: sink !== null && sink.audio !== null
    readonly property bool muted: hasAudio ? sink.audio.muted : false
    readonly property real volume: hasAudio ? Math.max(0, Math.min(1, sink.audio.volume)) : 0

    // ── Homelab : grille de services (celle du panneau Homepage) qui prolonge la carte vers le haut.
    property bool showHomelab: false
    onShowHomelabChanged: { HomepageStatus.panelOpen = showHomelab; if (showHomelab) { HomepageStatus.refresh(); if (!Homelab.locked) Homelab.checkIfStale(Homelab.staleMinutes); showPower = false; showNight = false; showModes = false; showTray = false; } }
    // Alimentation : la carte s'étend vers le haut, un seul panneau à la fois.
    // Un panneau (Homelab, mises à jour, alimentation) remplace la rangée d'icônes tant qu'il est ouvert.
    /** Panneau « Écrans » : petite carte qui s'ouvre au clic sur l'icône des écrans (modes Étendre / Dupliquer / Externe seul / Portable seul). */
    property bool showModes: false
    /** Vue de la carte « Modes » : "energie" (profils d'énergie) ou "ecrans" (modes d'écran). Un bouton du dock pour chacune. */
    property string modesView: "energie"
    function openModes(v) { if (showModes && modesView === v) showModes = false; else { modesView = v; showModes = true; } }
    onShowModesChanged: if (showModes) { showHomelab = false; showPower = false; showNight = false; showTray = false; }
    /** Menu « … » : Terminal, lanceurs perso, etc. (petite carte qui remplace la rangée comme les autres panneaux). */
    property bool showMore: false
    onShowMoreChanged: if (showMore) { showHomelab = false; showPower = false; showNight = false; showModes = false; showTray = false; }
    Connections {
        target: win
        function onShowHomelabChanged() { if (win.showHomelab) win.showMore = false; }
        function onShowPowerChanged() { if (win.showPower) win.showMore = false; }
        function onShowNightChanged() { if (win.showNight) win.showMore = false; }
        function onShowModesChanged() { if (win.showModes) win.showMore = false; }
        function onShowTrayChanged() { if (win.showTray) win.showMore = false; }
    }
    readonly property bool panelOpen: showHomelab || showPower || showNight || showModes || showTray || showMore
    function closePanels() { showHomelab = false; showPower = false; showNight = false; showModes = false; showTray = false; showMore = false; }
    /** Applis en arrière-plan (icônes StatusNotifier), hors applets réseau / Bluetooth que l'île dessine déjà : bouton + panneau « Quitter ». */
    property bool showTray: false
    readonly property var trayList: SystemTray.items.values.filter(function (it) {
        var key = ((it.id || "") + " " + (it.title || "") + " " + (it.tooltipTitle || "")).toLowerCase();
        return !/(nm[ _-]?applet|blueman|network[- ]?manager|bluetooth[- ]?manager)/.test(key);
    })
    function trayName(it) {
        var n = it.title || it.tooltipTitle || it.id || "";
        return String(n).replace(/_status_icon_\d+$/, "").replace(/_/g, " ");
    }
    onShowTrayChanged: if (showTray) { showHomelab = false; showPower = false; showNight = false; showModes = false; }
    onTrayListChanged: if (trayList.length === 0) showTray = false
    property bool showPower: false
    /** Réglages du mode nuit (clic droit sur la lune) : carte qui sort du dock comme Alimentation. */
    property bool showNight: false
    /** Mode cours : plus de filtre de nuit, le panneau se referme s'il était ouvert. */
    Connections { target: Cours; function onActiveChanged() { if (Cours.active) win.showNight = false; } }
    onShowNightChanged: if (showNight) { showHomelab = false; showPower = false; showModes = false; showTray = false; }
    onShowPowerChanged: if (showPower) { showHomelab = false; showNight = false; showModes = false; showTray = false; }
    readonly property var hlItems: {
        var l = [];
        for (var i = 0; i < HomepageStatus.groups.length; i++)
            for (var k = 0; k < HomepageStatus.groups[i].items.length; k++) l.push(HomepageStatus.groups[i].items[k]);
        return l.filter(function (x) { return Flags.homepageHidden.indexOf('"' + x.name + '"') < 0; });
    }
    readonly property var hlOffline: hlItems.filter(function (x) { return !x.up; })


    // ── Boutons du dock : ordre et présence réglables (Réglages › Île › Dock du bas › Boutons du dock, flag dockLayout).
    /** Lanceurs personnalisés (Réglages › Dock › Lanceurs) : [{ id, name, icon, cmd }], clé « c:<id> » dans la disposition. */
    readonly property var customs: {
        try { var a = JSON.parse(Flags.dockCustom || "[]"); return Array.isArray(a) ? a : []; } catch (e) { return []; }
    }
    readonly property var dockKeys: ["moon", "power", "energie", "ecrans", "terminal", "clipboard", "capture", "phonebox", "tray", "maj", "cours", "more"]
        .concat(customs.map(function (c) { return "c:" + c.id; }))
    readonly property var layoutKeys: {
        var out = [], seen = {};
        var parts = String(Flags.dockLayout || "").split(",");
        for (var i = 0; i < parts.length; i++) {
            var k = parts[i].trim();
            if (dockKeys.indexOf(k) >= 0 && !seen[k]) { seen[k] = true; out.push(k); }
        }
        return out;
    }
    /** Conditions d'affichage de chaque bouton (selon le style et l'état) ; un bouton absent de la disposition n'est jamais montré. */
    readonly property var wantMap: ({
        moon: !Cours.active,
        power: true,
        energie: true, ecrans: Displays.connected,   // modes d'écran : seulement quand un écran externe est branché
        terminal: true, clipboard: true, capture: true,
        phonebox: true,
        tray: trayList.length > 0,
        maj: true, cours: true, more: moreEntries.length > 0
    })
    // Écran externe débranché : la carte des modes d'écran se ferme avec le bouton.
    Connections {
        target: Displays
        function onConnectedChanged() { if (!Displays.connected && win.showModes && win.modesView === "ecrans") win.showModes = false; }
    }
    Component.onCompleted: Qt.callLater(win.reopen)
    /** Boutons dans l'ordre des Réglages › Dock (plus de tri automatique par usage). */
    readonly property var orderedKeys: layoutKeys
    /** Bouton « … » présent dans la disposition : Terminal, Presse-papier, Capture et lanceurs perso passent dans son menu au lieu de la rangée. */
    readonly property bool hasMore: layoutKeys.indexOf("more") >= 0
    function folded(k) { return hasMore && (k === "terminal" || k === "clipboard" || k === "capture" || k.indexOf("c:") === 0); }
    readonly property var shownKeys: orderedKeys.filter(function (k) { return (wantMap[k] === true || k.indexOf("c:") === 0) && !folded(k); })
    readonly property var moreEntries: {
        var out = [];
        if (!hasMore) return out;
        for (var i = 0; i < layoutKeys.length; i++) {
            var k = layoutKeys[i];
            if (k === "terminal") out.push({ key: k, name: "Terminal", glyph: "terminal" });
            else if (k === "clipboard") out.push({ key: k, name: "Presse-papier", glyph: "clipboard" });
            else if (k === "capture") out.push({ key: k, name: ScreenRec.recording ? "Arrêter" : "Capture", glyph: ScreenRec.recording ? "record" : "camera" });
            else if (k.indexOf("c:") === 0)
                for (var j = 0; j < customs.length; j++)
                    if ("c:" + customs[j].id === k) out.push({ key: k, name: customs[j].name || customs[j].cmd, glyph: customs[j].icon || "grid", cmd: String(customs[j].cmd || "") });
        }
        return out;
    }
    function runMore(e) {
        var ipc = ["qs", "-p", win.home + "/.config/quickshell/dynamique-island", "ipc", "call", "dynamique-island"];
        if (e.key === "terminal") Quickshell.execDetached(["kitty"]);
        else if (e.key === "clipboard") Quickshell.execDetached(ipc.concat(["clipboard", ""]));
        else if (e.key === "capture") { if (ScreenRec.recording) ScreenRec.stop(); else Quickshell.execDetached([win.home + "/.config/Scripts/system/ile/hyprquickshot-launch.sh"]); }
        else if (e.cmd !== undefined) Quickshell.execDetached(["sh", "-c", e.cmd]);
        showMore = false;
        open = false;
    }
    /** Largeur d'un bouton : 40 px, sauf le sélecteur de profils (3 en 1). Écart de 10 px entre deux boutons. */
    /** Sélecteur de profils réduit à une seule pastille (profil actif) ; un clic le déplie, choisir un profil le replie. */
    property bool profilsOpen: false
    function itemW(k) { return k === "maj" ? 76 : (k === "profils" ? (profilsOpen ? 112 : 40) : 40); }
    /** Position x de chaque bouton affiché (somme des largeurs précédentes). */
    readonly property var slotXs: {
        var m = {}, x = 0;
        for (var i = 0; i < shownKeys.length; i++) { m[shownKeys[i]] = x; x += itemW(shownKeys[i]) + 10; }
        return m;
    }
    readonly property real rowW: Math.max(0, shownKeys.reduce(function (s, k) { return s + itemW(k) + 10; }, 0) - 10)

    /** Dynamic « Complet » : même forme que l'île du haut (détachée du bord, même marge, arrondie partout). En Barre : collée au bord. */
    readonly property bool floating: DockPins.floating
    readonly property real lift: DockPins.lift(win.screen)
    /** Surélevé comme le dock de GNOME : le double de la marge de l'île. */
    readonly property real gap: floating && win.screen ? 0 * Flags.gapFor(win.screen.name) * (win.screen.height / 1080) * Flags.scaleFor(win.screen.name) : 0
    /** Agrandissement du dock (boutons et panneaux). */
    readonly property bool internalScreen: win.screen !== null && /^eDP/.test(win.screen.name)
    /** Taille de base 1,15 × réglage « Taille du dock » (85 % par défaut) × réglage « Taille sur l'écran du portable » (écran intégré, plus petit à l'œil à pixels égaux). */
    readonly property real zoom: DockPins.zoomFor(win.screen)
    /** Masquage automatique coupé : le dock reste affiché ; seuls ses panneaux se referment. */
    readonly property bool pinned: DockPins.dock
    onPinnedChanged: if (enabledDock) open = pinned
    function reopen() { if (win.pinned && win.enabledDock) win.open = true; }

    /** Adaptation à la largeur de l'écran : au-delà de la place disponible, la carte se réduit (jamais en dessous de 60 %). */
    readonly property real fit: win.screen ? Math.max(0.55, Math.min(1, (win.screen.width - 2 * 170) / Math.max(1, (card.width + 16) * zoom))) : 1

    property bool open: false
    /** PhoneBox : état du service utilisateur phonebox.service, relu à chaque ouverture du dock et après un clic. */
    property bool phoneboxOn: false
    Process {
        id: pbCheck
        command: ["systemctl", "--user", "is-active", "--quiet", "phonebox.service"]
        onExited: (code) => win.phoneboxOn = code === 0
    }
    Process {
        id: pbToggle
        onExited: pbCheck.running = true
    }
    onEnabledDockChanged: if (enabledDock) reopen(); else { open = false; showHomelab = false; showPower = false; showNight = false; showModes = false; showTray = false; showMore = false; }
    onOpenChanged: { if (open) { SshKeys.refresh(); pbCheck.running = true; } else { showHomelab = false; showPower = false; showNight = false; showModes = false; showTray = false; showMore = false; profilsOpen = false; if (pinned) Qt.callLater(win.reopen); } }

    // Suit l'écran qui a le focus (portable ou externe) : le dock et les coins apparaissent là où vous travaillez.
    screen: pinned ? DockPins.screen : (Quickshell.screens.find(function (sc) { return sc.name === FocusMon.name; }) || Quickshell.screens[0])
    visible: wanted && FocusMon.settled
    color: "transparent"
    exclusionMode: ExclusionMode.Ignore
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.namespace: "dynamique-island-bottomdock"
    WlrLayershell.keyboardFocus: WlrKeyboardFocus.None
    anchors { bottom: true; left: true; right: true }
    implicitHeight: 740

    mask: Region {
        Region { item: win.enabledDock ? (win.open ? zone : peek) : null }
    }

    /** Ouvert au clavier (Super+Maj+H) : reste ouvert jusqu'au prochain appui ou jusqu'à ce que la souris prenne la main. */
    property bool kbOpen: false
    Timer { id: closeTimer; interval: Flags.dockCloseDelay; onTriggered: if (!win.kbOpen) { if (win.pinned) win.closePanels(); else win.open = false; } }

    // Raccourci clavier : qs -p ~/.config/quickshell/dynamique-island ipc call dock homelab
    IpcHandler {
        target: "dock"
        function homelab(): void {
            if (!win.wanted) return;
            if (win.open && win.showHomelab) { win.showHomelab = false; win.kbOpen = false; win.open = false; }
            else { win.kbOpen = true; win.open = true; win.showHomelab = true; }
        }
        /** Ouvre / ferme le dock seul (rangée d'icônes), sans panneau. */
        function toggle(): void {
            if (!win.wanted) return;
            if (win.open) { win.closePanels(); win.kbOpen = false; win.open = false; }
            else { win.kbOpen = true; win.open = true; }
        }
        /** Ouvre / ferme le menu « … » (Terminal, lanceurs perso). */
        function more(): void {
            if (!win.wanted || win.moreEntries.length === 0) return;
            if (win.open && win.showMore) { win.showMore = false; win.kbOpen = false; win.open = false; }
            else { win.closePanels(); win.kbOpen = true; win.open = true; win.showMore = true; }
        }
        /** Menu Arch (GitHub, Saveconfig, clé USB, mises à jour) : une carte dans l'île, plus de panneau dans le dock. */
        function maj(): void {
            if (!win.wanted) return;
            ArchMenu.toggle(win.screen ? win.screen.name : "");
        }
        /** Panneau « Applis en arrière-plan » (icônes de la zone de notification, bouton Quitter). */
        function tray(): void {
            if (!win.wanted || win.trayList.length === 0) return;
            if (win.open && win.showTray) { win.showTray = false; win.kbOpen = false; win.open = false; }
            else { win.kbOpen = true; win.open = true; win.showTray = true; }
        }
        function energie(): void {
            if (!win.wanted) return;
            if (win.open && win.showModes && win.modesView === "energie") { win.showModes = false; win.kbOpen = false; win.open = false; }
            else { win.kbOpen = true; win.open = true; win.modesView = "energie"; win.showModes = true; }
        }
        function ecrans(): void {
            if (!win.wanted) return;
            if (win.open && win.showModes && win.modesView === "ecrans") { win.showModes = false; win.kbOpen = false; win.open = false; }
            else { win.kbOpen = true; win.open = true; win.modesView = "ecrans"; win.showModes = true; }
        }
        function night(): void {
            if (!win.wanted || Cours.active) return;
            if (win.open && win.showNight) { win.showNight = false; win.kbOpen = false; win.open = false; }
            else { win.kbOpen = true; win.open = true; win.showNight = true; }
        }
        function power(): void {
            if (!win.wanted) return;
            if (win.open && win.showPower) { win.showPower = false; win.kbOpen = false; win.open = false; }
            else { win.kbOpen = true; win.open = true; win.showPower = true; }
        }
    }

    // ── Petit contour du bord bas (état replié) : même zone qui détecte le survol
    Item {
        id: peek
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.bottom: parent.bottom
        width: card.width * win.fit * win.zoom
        height: 14 + win.lift
        HoverHandler {
            enabled: win.enabledDock && Flags.dockOpenOnHover
            onHoveredChanged: if (hovered) { closeTimer.stop(); win.open = true; }
        }
        // Au repos : la bordure ; un clic ouvre aussi le dock (utile quand l'ouverture au survol est coupée).
        DockHandle {
            anchors.horizontalCenter: parent.horizontalCenter
            anchors.bottom: parent.bottom
            anchors.bottomMargin: win.lift
            width: card.width * win.fit * win.zoom * 0.5
            shown: win.enabledDock && !win.open
        }
        MouseArea {
            anchors.fill: parent
            cursorShape: Qt.PointingHandCursor
            enabled: win.enabledDock && !win.open
            onClicked: { closeTimer.stop(); win.open = true; }
        }
    }

    // ── Bouton rond du dock
    component DockButton: Item {
        id: btn
        property string key: ""
        readonly property int slot: win.shownKeys.indexOf(key)
        visible: key === "" || slot >= 0   // sans clé : bouton d'un panneau (Alimentation), jamais masqué par la disposition
        x: win.slotXs[key] !== undefined ? win.slotXs[key] : 0
        Behavior on x { NumberAnimation { duration: Motion.fast; easing.type: Easing.OutCubic } }
        property string glyph: ""
        /** Côté du glyphe : 18 px ; le logo Arch (tracé plein cadre, sans marge) est réduit pour avoir le même poids que les autres. */
        property real glyphSize: glyph === "arch" ? 15 : 18
        property color tint: Theme.cream
        property string tip: ""
        property bool hold: false          // appui maintenu requis
        property bool active: false        // fonction allumée (fond teinté)
        property string glyphPressed: ""   // glyphe affiché pendant l'appui (œil qui se ferme)
        property int badge: 0              // pastille de nombre en haut à droite (0 = aucune)
        property var icons: []             // vraies icônes d'applis (sources d'image) : remplacent le glyphe, 3 au plus qui se chevauchent
        property bool alert: false         // témoin lumineux rouge (pulse doucement) en haut à droite
        property real progress: 0          // 0..1 pendant l'appui maintenu
        signal activated()
        signal secondary()                 // clic droit
        width: 40
        height: 40


        // Animation façon Cadre : les boutons « popent » en cascade (rebond), le survol grossit, l'appui écrase.
        property int order: slot
        property real appear: 0
        property real pressTarget: (ma.pressed ? 0.92 : (ma.containsMouse ? 1.07 : 1))
        property real press: pressTarget
        scale: appear * press
        Behavior on press { NumberAnimation { duration: Motion.ms(160); easing.type: Easing.OutBack; easing.overshoot: 1.2 } }
        opacity: Math.min(1, appear * 1.4)
        Connections {
            target: win
            function onOpenChanged() { if (win.open) popAnim.restart(); else { popAnim.stop(); btn.appear = 0; } }
        }
        Component.onCompleted: if (win.open) btn.appear = 1
        SequentialAnimation {
            id: popAnim
            PropertyAction { target: btn; property: "appear"; value: 0 }
            PauseAnimation { duration: Motion.ms(90 + btn.order * 50) }
            NumberAnimation { target: btn; property: "appear"; to: 1; duration: Motion.ms(420); easing.type: Easing.OutBack; easing.overshoot: 1.5 }
        }
        Rectangle {
            id: bg
            anchors.fill: parent
            radius: width / 2
            color: btn.active ? Qt.alpha(btn.tint, 0.25) : (ma.containsMouse || ma.pressed ? Ui.tileOn : Ui.tileOff)
            Behavior on color { ColorAnimation { duration: Motion.fast } }
        }
        // Remplissage de l'appui maintenu (monte du bas).
        Rectangle {
            visible: btn.hold && btn.progress > 0
            anchors.left: parent.left; anchors.right: parent.right; anchors.bottom: parent.bottom
            height: parent.height * btn.progress
            radius: width / 2
            color: Qt.alpha(Theme.stateBad, 0.55)
            clip: true
        }
        Rectangle {
            visible: btn.badge > 0
            anchors.top: parent.top; anchors.right: parent.right
            anchors.topMargin: -3; anchors.rightMargin: -3
            width: Math.max(17, bdg.implicitWidth + 9); height: 17; radius: 8.5
            color: Theme.cream   // pastille monochrome (plus d'orange)
            z: 5
            Text { id: bdg; anchors.centerIn: parent; text: btn.badge; color: Theme.cardBot; font.family: Theme.font; font.pixelSize: 10; font.weight: Font.Bold }
        }
        // Témoin rouge : un point avec un halo qui pulse (serveurs injoignables, services hors ligne…).
        Item {
            visible: btn.alert
            anchors.top: parent.top; anchors.right: parent.right
            anchors.topMargin: -2; anchors.rightMargin: -2
            width: 12; height: 12
            z: 6
            Rectangle {
                id: alertHalo
                anchors.centerIn: parent
                width: 20; height: 20; radius: 12
                color: Qt.alpha(Theme.stateBad, 0.45)
                SequentialAnimation on opacity {
                    running: btn.alert
                    loops: Animation.Infinite
                    NumberAnimation { from: 0.15; to: 0.9; duration: Motion.ms(900); easing.type: Easing.InOutSine }
                    NumberAnimation { from: 0.9; to: 0.15; duration: Motion.ms(900); easing.type: Easing.InOutSine }
                }
            }
            Rectangle {
                anchors.centerIn: parent
                width: 10; height: 10; radius: 4
                color: Theme.stateBad
                border.width: 1.5; border.color: Qt.alpha("#ffffff", 0.35)
            }
        }
        Item {
            visible: btn.icons.length > 0
            anchors.fill: parent
            Repeater {
                model: btn.icons.slice(0, 3)
                delegate: Image {
                    required property var modelData
                    required property int index
                    readonly property int n: Math.min(3, btn.icons.length)
                    width: 17; height: 17
                    x: (btn.width - (17 + (n - 1) * 9)) / 2 + index * 9
                    anchors.verticalCenter: parent.verticalCenter
                    z: n - index
                    source: modelData
                    sourceSize.width: 34; sourceSize.height: 34
                    fillMode: Image.PreserveAspectFit
                    asynchronous: true
                }
            }
        }
        GlyphIcon {
            visible: btn.icons.length === 0
            forceMaterial: true
            anchors.centerIn: parent
            width: btn.glyphSize; height: btn.glyphSize
            name: ma.pressed && btn.glyphPressed !== "" ? btn.glyphPressed : btn.glyph
            color: btn.tint
            stroke: 1.8
        }

        NumberAnimation {
            id: holdAnim
            target: btn
            property: "progress"
            from: 0; to: 1
            duration: 1100
            onFinished: { btn.progress = 0; btn.activated(); }
        }
        MouseArea {
            id: ma
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            acceptedButtons: Qt.LeftButton | Qt.RightButton
            onPressed: (m) => { if (btn.hold && m.button === Qt.LeftButton) holdAnim.restart(); }
            onReleased: if (btn.hold && holdAnim.running) { holdAnim.stop(); btn.progress = 0; }
            onCanceled: if (btn.hold && holdAnim.running) { holdAnim.stop(); btn.progress = 0; }
            onClicked: (m) => { if (m.button === Qt.RightButton) btn.secondary(); else if (!btn.hold) { btn.activated(); } }
        }
        // Info-bulle simple
        Rectangle {
            visible: ma.containsMouse && btn.tip !== ""
            anchors.horizontalCenter: parent.horizontalCenter
            anchors.bottom: parent.top
            anchors.bottomMargin: 8
            width: tipText.implicitWidth + 16
            height: 22
            radius: 12
            color: Theme.cardTop
            border.width: 1
            border.color: Ui.edge
            Text {
                id: tipText
                anchors.centerIn: parent
                text: btn.tip
                color: Theme.cream
                font.family: Theme.font
                font.pixelSize: 11
            }
        }
    }

    /** Bouton « 3 en 1 » : une capsule de trois pastilles (logo, info-bulle, pastille de nombre éventuelle) ; `cur` = pastille allumée
     *  (-1 = aucune) ; signal `picked(i)` au clic. Sert aux profils d'énergie et aux mises à jour. */
    component DockTriple: Item {
        id: ps
        property string key: ""
        property var glyphs: []
        property var tips: []
        property var badges: [0, 0, 0]
        /** Témoin rouge qui pulse sur une pastille (ex. clé SSH manquante). */
        property var alerts: [false, false, false]
        property int cur: -1
        /** Repliable : réduit à la pastille `cur` tant que `expanded` est faux ; `expandRequested` demande le dépliage. */
        property bool collapsible: false
        property bool expanded: true
        readonly property bool shut: collapsible && !expanded
        signal picked(int i)
        signal expandRequested()
        readonly property int slot: win.shownKeys.indexOf(key)
        visible: slot >= 0
        x: win.slotXs[key] !== undefined ? win.slotXs[key] : 0
        Behavior on x { NumberAnimation { duration: Motion.fast; easing.type: Easing.OutCubic } }
        width: shut ? 40 : 4 + glyphs.length * 36
        height: 40
        property int hov: -1
        // Même apparition en cascade que les autres boutons.
        property int order: slot
        property real appear: 0
        scale: appear
        opacity: Math.min(1, appear * 1.4)
        Connections {
            target: win
            function onOpenChanged() { if (win.open) psPop.restart(); else { psPop.stop(); ps.appear = 0; } }
        }
        Component.onCompleted: if (win.open) ps.appear = 1
        SequentialAnimation {
            id: psPop
            PropertyAction { target: ps; property: "appear"; value: 0 }
            PauseAnimation { duration: Motion.ms(90 + ps.order * 50) }
            NumberAnimation { target: ps; property: "appear"; to: 1; duration: Motion.ms(420); easing.type: Easing.OutBack; easing.overshoot: 1.5 }
        }
        Rectangle { anchors.fill: parent; radius: height / 2; color: Ui.tileOff }
        // Pastille allumée : glisse d'un élément à l'autre.
        Rectangle {
            visible: ps.cur >= 0
            y: 2; width: 36; height: 36; radius: 18
            x: ps.shut ? 2 : 2 + Math.max(0, ps.cur) * 36
            color: Qt.alpha(Dyn.primary, 0.25)
            Behavior on x { NumberAnimation { duration: Motion.ms(220); easing.type: Easing.OutCubic } }
        }
        Repeater {
            model: ps.glyphs
            delegate: Item {
                id: seg
                required property string modelData
                required property int index
                visible: !ps.shut || index === ps.cur
                x: ps.shut ? 2 : 2 + index * 36; y: 2; width: 36; height: 36
                GlyphIcon {
                    forceMaterial: true
                    anchors.centerIn: parent
                    width: seg.modelData === "arch" ? 14 : 16; height: width
                    name: seg.modelData
                    color: seg.index === ps.cur ? Dyn.primary : Theme.cream
                    stroke: 1.8
                }
                Rectangle {
                    visible: (ps.badges[seg.index] || 0) > 0
                    anchors.top: parent.top; anchors.right: parent.right
                    anchors.topMargin: -2; anchors.rightMargin: -2
                    width: Math.max(15, bdgTxt.implicitWidth + 8); height: 15; radius: 7.5
                    color: Theme.cream
                    z: 5
                    Text { id: bdgTxt; anchors.centerIn: parent; text: ps.badges[seg.index] || 0; color: Theme.cardBot; font.family: Theme.font; font.pixelSize: 9; font.weight: Font.Bold }
                }
                Rectangle {
                    visible: !!ps.alerts[seg.index]
                    anchors.top: parent.top; anchors.right: parent.right
                    anchors.topMargin: 3; anchors.rightMargin: 3
                    width: 9; height: 9; radius: 4.5
                    color: Theme.stateBad
                    border.width: 1; border.color: Qt.alpha("#ffffff", 0.35)
                    z: 6
                }
                MouseArea {
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onContainsMouseChanged: { if (containsMouse) ps.hov = seg.index; else if (ps.hov === seg.index) ps.hov = -1; }
                    onClicked: { if (ps.shut) ps.expandRequested(); else ps.picked(seg.index); }
                }
            }
        }
        Rectangle {
            visible: ps.hov >= 0 && !!ps.tips[ps.hov]
            anchors.horizontalCenter: parent.horizontalCenter
            anchors.bottom: parent.top
            anchors.bottomMargin: 8
            width: psTip.implicitWidth + 16
            height: 22
            radius: 12
            color: Theme.cardTop
            border.width: 1
            border.color: Ui.edge
            Text {
                id: psTip
                anchors.centerIn: parent
                text: ps.hov >= 0 ? (ps.tips[ps.hov] || "") + (ps.shut ? " · clic : choisir un profil" : (ps.hov === ps.cur ? " · actif" : "")) : ""
                color: Theme.cream
                font.family: Theme.font
                font.pixelSize: 11
            }
        }
    }

    component DockPill: Rectangle {
        id: dp
        property string text: ""
        property bool primary: false
        property bool off: false
        signal clicked()
        width: dpt.implicitWidth + 28
        height: 32
        radius: 16
        opacity: dp.off ? 0.45 : 1
        color: dp.primary ? (dpm.containsMouse && !dp.off ? Qt.lighter(Ui.activeFill, 1.12) : Ui.activeFill) : (dpm.containsMouse && !dp.off ? Ui.tonalHover : Ui.tonal)
        Behavior on color { ColorAnimation { duration: Motion.fast } }
        scale: dpm.pressed && !dp.off ? 0.95 : 1
        Behavior on scale { NumberAnimation { duration: Motion.ms(120); easing.type: Easing.OutBack } }
        Text { id: dpt; anchors.centerIn: parent; text: dp.text; color: dp.primary ? Ui.activeText : Theme.cream; font.family: Theme.font; font.pixelSize: 12; font.weight: Font.DemiBold }
        MouseArea { id: dpm; anchors.fill: parent; hoverEnabled: true; enabled: !dp.off; cursorShape: Qt.PointingHandCursor; onClicked: dp.clicked() }
    }

    /** Info-bulle au survol (même style que celle des boutons du dock) : à poser dans l'élément survolé. */
    component HoverTip: Rectangle {
        property bool shown: false
        property string text: ""
        z: 20
        visible: shown && text !== ""
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.bottom: parent.top
        anchors.bottomMargin: 6
        width: hoverTipText.implicitWidth + 16
        height: 22
        radius: 12
        color: Theme.cardTop
        border.width: 1
        border.color: Ui.edge
        Text { id: hoverTipText; anchors.centerIn: parent; text: parent.text; color: Theme.cream; font.family: Theme.font; font.pixelSize: 11 }
    }

    // ── Carte ouverte
    Item {
        id: zone
        // Zone de survol et de clic : la carte telle qu'affichée (agrandie) plus la marge jusqu'au bord de l'écran.
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.bottom: parent.bottom
        width: card.width * win.fit * win.zoom
        height: card.height * win.fit * win.zoom + win.gap
        HoverHandler {
            enabled: win.open
            onHoveredChanged: { if (hovered) { closeTimer.stop(); win.kbOpen = false; } else closeTimer.restart(); }
        }

        Rectangle {
            id: card
            // Les panneaux (Mises à jour, Homelab) sont dessinés pour un dock large : en mode réduit (3 boutons), la carte
            // s'élargit à leur largeur quand un panneau est ouvert, sinon leurs boutons dépassaient.
            width: Math.max(row.implicitWidth + 28, win.panelOpen ? 420 : 0)   // les panneaux prennent exactement la largeur du dock
            height: win.panelOpen ? 28 + (win.showHomelab ? hlPanel.height : 0) + (win.showPower ? pwPanel.height : 0) + (win.showNight ? nightPanel.height : 0) + (win.showModes ? modesPanel.height : 0) + (win.showTray ? trayPanel.height : 0) + (win.showMore ? morePanel.height : 0) : 56
            Behavior on height { NumberAnimation { duration: Motion.fast; easing.type: Easing.OutCubic } }
            anchors.horizontalCenter: parent.horizontalCenter
            anchors.bottom: parent.bottom
            anchors.bottomMargin: win.open ? win.gap : -(height + 4)
            Behavior on anchors.bottomMargin { NumberAnimation { duration: win.open ? 420 : 260; easing.type: win.open ? Easing.OutQuart : Easing.InCubic } }
            Behavior on width { NumberAnimation { duration: Motion.fast; easing.type: Easing.OutCubic } }
            opacity: win.open ? 1 : 0
            Behavior on opacity { NumberAnimation { duration: win.open ? 160 : 120 } }
            // Effet Dynamic Island : la carte se déploie depuis une petite capsule du bord bas, avec un léger rebond.
            transformOrigin: Item.Bottom
            scale: (win.open ? 1 : 0.55) * win.fit * win.zoom
            Behavior on scale { NumberAnimation { duration: win.open ? 520 : 240; easing.type: win.open ? Easing.OutBack : Easing.InCubic; easing.overshoot: 1.6 } }
            radius: 28
            topLeftRadius: 28
            topRightRadius: 28
            bottomLeftRadius: win.floating ? 28 : 0
            bottomRightRadius: win.floating ? 28 : 0
            // Barre seule : un peu transparente ; dès qu'un panneau (fenêtre) s'ouvre, fond plein.
            color: Ui.liquid ? (win.panelOpen ? Qt.alpha(DockPins.fill, 0.92) : DockPins.fill) : Qt.alpha(Ui.material ? Ui.surface : Theme.cardTop, win.panelOpen ? 1 : DockPins.fillAlpha)
            Behavior on color { ColorAnimation { duration: Motion.fast } }
            // Aucun contour (demande du 12/12/2026) : ni liseré ni GlassRim.
            border.width: 0


            // Plus : Terminal, presse-papier, capture et lanceurs perso rangés dans une petite carte (bouton « … »).
            Column {
                id: morePanel
                visible: win.showMore
                opacity: win.showMore ? 1 : 0
                Behavior on opacity { NumberAnimation { duration: Motion.fast } }
                anchors.left: parent.left; anchors.right: parent.right
                anchors.top: parent.top
                anchors.margins: 14
                spacing: 10
                Grid {
                    anchors.horizontalCenter: parent.horizontalCenter
                    columns: Math.max(1, Math.min(4, win.moreEntries.length))
                    spacing: 8
                    Repeater {
                        model: win.showMore ? win.moreEntries : []
                        delegate: Rectangle {
                            id: mtile
                            required property var modelData
                            width: 56; height: 52; radius: 16
                            color: mma.containsMouse ? Ui.tileOn : Ui.tileOff
                            Behavior on color { ColorAnimation { duration: Motion.fast } }
                            GlyphIcon { forceMaterial: true; anchors.centerIn: parent; width: 22; height: 22; name: mtile.modelData.glyph; color: Theme.cream; stroke: 1.8 }
                            MouseArea { id: mma; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: win.runMore(mtile.modelData) }
                            HoverTip { shown: mma.containsMouse; text: mtile.modelData.name }
                        }
                    }
                }
            }

            // Homelab : services en ligne, Kuma, hors ligne nommés, mises à jour des serveurs (grille des logos retirée le 05/12/2026).
            Column {
                id: hlPanel
                visible: win.showHomelab
                opacity: win.showHomelab ? 1 : 0
                Behavior on opacity { NumberAnimation { duration: Motion.fast } }
                anchors.left: parent.left; anchors.right: parent.right
                anchors.top: parent.top
                anchors.margins: 14
                anchors.topMargin: 14
                spacing: 10
                // Services hors ligne, nommés (sinon rien).
                Text {
                    visible: win.hlOffline.length > 0
                    width: parent.width
                    wrapMode: Text.Wrap
                    text: "Hors ligne : " + win.hlOffline.map(function (x) { return x.name; }).join(", ")
                    color: Theme.stateBad
                    font.family: Theme.font; font.pixelSize: 11; font.weight: Font.DemiBold
                }
                // Mises à jour des serveurs (apt) : état, détail des paquets en attente, lancement et vérification.
                Text {
                    visible: Homelab.locked || Homelab.running || Homelab.checking || !Homelab.known || Homelab.toUpdate > 0
                    width: parent.width; wrapMode: Text.Wrap
                    horizontalAlignment: Text.AlignHCenter
                    text: Homelab.locked ? "Clé SSH verrouillée"
                        : Homelab.running ? (Homelab.line.length > 0 ? Homelab.line : "Mise à jour des serveurs…")
                        : Homelab.checking ? "Vérification " + (Homelab.total > 0 ? Homelab.done + "/" + Homelab.total : "…")
                            + (Homelab.toUpdate > 0 ? " · à mettre à jour : " + Homelab.toUpdateNames.join(", ") : "")
                        : !Homelab.known ? "Mises à jour : pas encore vérifié"
                        : Homelab.toUpdate > 0 ? "À mettre à jour : " + Homelab.toUpdateNames.join(", ")
                        : "Serveurs à jour"
                    color: Homelab.toUpdate > 0 && !Homelab.running ? Dyn.primary : Theme.subtle
                    font.family: Theme.font; font.pixelSize: 11; font.weight: Font.DemiBold
                }
                Column {
                    visible: false
                    width: parent.width
                    spacing: 1
                    Repeater {
                        model: Homelab.pkgLines.slice(0, 8)
                        delegate: Item {
                            id: pkRow
                            required property var modelData
                            width: parent.width
                            height: modelData.kind === "pkg" ? 18 : 14
                            Text {
                                anchors.left: parent.left
                                anchors.leftMargin: pkRow.modelData.kind === "sub" ? 10 : 0
                                anchors.right: pkVer.visible ? pkVer.left : parent.right
                                anchors.rightMargin: 8
                                anchors.verticalCenter: parent.verticalCenter
                                elide: Text.ElideRight
                                text: pkRow.modelData.text
                                color: pkRow.modelData.kind === "pkg" ? Theme.cream : Theme.subtle
                                font.family: Theme.font
                                font.pixelSize: pkRow.modelData.kind === "pkg" ? 12 : 10
                                font.weight: pkRow.modelData.kind === "pkg" ? Font.DemiBold : Font.Normal
                            }
                            Text {
                                id: pkVer
                                visible: pkRow.modelData.kind === "pkg" && pkRow.modelData.ver.length > 0
                                anchors.right: parent.right
                                anchors.verticalCenter: parent.verticalCenter
                                text: pkRow.modelData.ver
                                color: Theme.subtle
                                font.family: Theme.font; font.pixelSize: 10
                            }
                        }
                    }
                    Text {
                        visible: Homelab.pkgLines.length > 8
                        text: "… et " + (Homelab.pkgLines.length - 8) + " lignes de plus (fenêtre Homelab)"
                        color: Theme.subtle; font.family: Theme.font; font.pixelSize: 10
                    }
                }
                // Sauvegardes : dernier instantané Backrest du homelab (rouge au-delà de 30 h, comme la sonde Kuma)
                // et dernière sauvegarde du PC sur clé USB (orange au-delà de 7 jours, comme le rappel de BackupUsb).
                Text {
                    readonly property bool hlLate: Sauvegardes.homelabHours > 30
                    readonly property bool usbLate: !BackupUsb.lastOk || BackupUsb.ageDays >= BackupUsb.staleDays
                    width: parent.width; wrapMode: Text.Wrap
                    horizontalAlignment: Text.AlignHCenter
                    text: "Sauvegardes : homelab "
                        + (Sauvegardes.homelabMs > 0 ? Sauvegardes.age(Sauvegardes.homelabMs) : Sauvegardes.homelabFailed ? "injoignable" : "…")
                        + " · clé USB " + (BackupUsb.lastOk ? Sauvegardes.age(BackupUsb.lastOk.getTime()) : "jamais")
                    color: hlLate ? Theme.stateBad : usbLate ? Theme.stateMid : Theme.subtle
                    font.family: Theme.font; font.pixelSize: 11; font.weight: Font.DemiBold
                }
                Row {
                    anchors.horizontalCenter: parent.horizontalCenter
                    spacing: 8
                    DockPill {
                        primary: true
                        // Grisé seulement quand il n'y a rien à faire ; la raison est écrite sur le bouton. Clé SSH verrouillée : un clic ouvre la carte des phrases.
                        // Une vérification en cours ne le grise pas : la mise à jour demandée attend qu'elle finisse (island-homelab.sh).
                        off: Homelab.running || Homelab.starting || Homelab.cleaning || (!Homelab.locked && Homelab.toUpdate === 0)
                        text: Homelab.running ? "En cours…" : Homelab.starting ? "Démarrage…" : Homelab.cleaning ? "Nettoyage…"
                            : Homelab.locked ? "Clé SSH verrouillée" : Homelab.toUpdate > 0 ? "Mettre à jour"
                            : Homelab.checking ? "Vérification…" : "Tout est à jour"
                        onClicked: { if (Homelab.locked) SshKeys.ask(); else Homelab.runPending(); }
                    }
                }
                Row {
                    anchors.horizontalCenter: parent.horizontalCenter
                    spacing: 8
                    // Fenêtre « Mises à jour en direct » (onglet Serveurs · homelab) : avancement serveur par serveur et journal en temps réel.
                    DockPill { text: "Détails"; onClicked: { Updates.openLive("homelab", ""); win.open = false; } }
                    DockPill { text: "Kuma"; onClicked: { KumaStatus.open(); win.open = false; } }
                }
            }

            // ── Alimentation : les cinq actions de la carte de l'île ; les trois destructives demandent un appui maintenu.
            Column {
                id: pwPanel
                visible: win.showPower
                opacity: win.showPower ? 1 : 0
                Behavior on opacity { NumberAnimation { duration: Motion.fast } }
                anchors.left: parent.left; anchors.right: parent.right
                anchors.top: parent.top
                anchors.margins: 14
                spacing: 10
                GlyphIcon { forceMaterial: true; anchors.horizontalCenter: parent.horizontalCenter; width: 20; height: 20; name: "shutdown"; color: Theme.cream; stroke: 1.8 }
                Row {
                    anchors.horizontalCenter: parent.horizontalCenter
                    spacing: 14
                    component PwAction: Column {
                        id: pa
                        property string glyph: ""
                        property string label: ""
                        property bool hold: false
                        property color tint: Theme.cream
                        signal run()
                        width: 40
                        DockButton { anchors.horizontalCenter: parent.horizontalCenter; glyph: pa.glyph; tint: pa.tint; hold: pa.hold; tip: pa.label; onActivated: pa.run() }
                    }
                    PwAction { glyph: "lock"; label: "Verrouiller"; onRun: { Quickshell.execDetached([win.home + "/.config/quickshell/dynamique-island/scripts/lock.sh"]); win.open = false; } }
                    PwAction { glyph: "logout"; label: "Fermer la session"; hold: true; onRun: Hyprland.dispatch("hl.dsp.exit()") }
                    PwAction { glyph: "reboot"; label: "Redémarrer"; hold: true; onRun: { Quickshell.execDetached([win.home + "/.config/Scripts/system/alimentation/clean-poweroff.sh", "reboot"]); win.open = false; } }
                    PwAction { glyph: "shutdown"; label: "Éteindre"; hold: true; onRun: { Quickshell.execDetached([win.home + "/.config/Scripts/system/alimentation/clean-poweroff.sh", "poweroff"]); win.open = false; } }
                }
                // Un seul interrupteur : activé = l'écran ne se verrouille pas (ni veille) ; désactivé = verrouillage normal, comme hypridle.
                Item {
                    id: swRow
                    readonly property bool isOn: Flags.keepAwake
                    width: pwPanel.width
                    height: 40
                    GlyphIcon { forceMaterial: true; anchors.left: parent.left; anchors.leftMargin: 6; anchors.verticalCenter: parent.verticalCenter; width: 18; height: 18; name: "awake"; color: swRow.isOn ? Dyn.primary : Theme.cream; stroke: 1.8 }
                    Rectangle {
                        id: swToggle
                        anchors.right: parent.right; anchors.verticalCenter: parent.verticalCenter
                        width: 44; height: 24; radius: 12
                        color: swRow.isOn ? Qt.alpha(Dyn.primary, 0.9) : Ui.tileOff
                        Behavior on color { ColorAnimation { duration: Motion.fast } }
                        Rectangle {
                            width: 18; height: 18; radius: 8
                            anchors.verticalCenter: parent.verticalCenter
                            x: swRow.isOn ? parent.width - width - 3 : 3
                            color: swRow.isOn ? Theme.cardBot : Theme.cream
                            Behavior on x { NumberAnimation { duration: Motion.fast; easing.type: Easing.OutCubic } }
                        }
                    }
                    MouseArea { id: swMa; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: Flags.keepAwake = !Flags.keepAwake }
                    HoverTip { shown: swMa.containsMouse; text: swRow.isOn ? "Mode veille : l'écran ne se verrouille pas" : "Mode veille : verrouillage normal" }
                }
                // Mode nuit (hyprsunset) : clic = activer / désactiver, clic droit = réglages du filtre.
                Item {
                    id: nightRow
                    visible: !Cours.active
                    readonly property bool isOn: win.nightOn
                    width: pwPanel.width
                    height: visible ? 32 : 0
                    GlyphIcon { forceMaterial: true; anchors.left: parent.left; anchors.leftMargin: 6; anchors.verticalCenter: parent.verticalCenter; width: 18; height: 18; name: "moon"; color: nightRow.isOn ? Dyn.primary : Theme.cream; stroke: 1.8 }
                    Rectangle {
                        id: nightToggle
                        anchors.right: parent.right; anchors.verticalCenter: parent.verticalCenter
                        width: 44; height: 24; radius: 12
                        color: nightRow.isOn ? Qt.alpha(Dyn.primary, 0.9) : Ui.tileOff
                        Behavior on color { ColorAnimation { duration: Motion.fast } }
                        Rectangle {
                            width: 18; height: 18; radius: 8
                            anchors.verticalCenter: parent.verticalCenter
                            x: nightRow.isOn ? parent.width - width - 3 : 3
                            color: nightRow.isOn ? Theme.cardBot : Theme.cream
                            Behavior on x { NumberAnimation { duration: Motion.fast; easing.type: Easing.OutCubic } }
                        }
                    }
                    MouseArea {
                        id: nightMa
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        acceptedButtons: Qt.LeftButton | Qt.RightButton
                        onClicked: (m) => { if (m.button === Qt.RightButton) win.showNight = true; else NightLight.toggleNow(); }
                    }
                    HoverTip { shown: nightMa.containsMouse; text: nightRow.isOn ? "Mode nuit : actif · clic droit : réglages" : "Mode nuit : inactif · clic droit : réglages" }
                }
                // Ne pas déranger : clic = activer / désactiver (tous les styles d'île).
                Item {
                    id: dndRow
                    readonly property bool isOn: Flags.dnd
                    width: pwPanel.width
                    height: visible ? 32 : 0
                    GlyphIcon { forceMaterial: true; anchors.left: parent.left; anchors.leftMargin: 6; anchors.verticalCenter: parent.verticalCenter; width: 18; height: 18; name: "dnd"; color: dndRow.isOn ? Dyn.primary : Theme.cream; stroke: 1.8 }
                    Rectangle {
                        id: dndToggle
                        anchors.right: parent.right; anchors.verticalCenter: parent.verticalCenter
                        width: 44; height: 24; radius: 12
                        color: dndRow.isOn ? Qt.alpha(Dyn.primary, 0.9) : Ui.tileOff
                        Behavior on color { ColorAnimation { duration: Motion.fast } }
                        Rectangle {
                            width: 18; height: 18; radius: 8
                            anchors.verticalCenter: parent.verticalCenter
                            x: dndRow.isOn ? parent.width - width - 3 : 3
                            color: dndRow.isOn ? Theme.cardBot : Theme.cream
                            Behavior on x { NumberAnimation { duration: Motion.fast; easing.type: Easing.OutCubic } }
                        }
                    }
                    MouseArea {
                        id: dndMa
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: Flags.dnd = !Flags.dnd
                    }
                    HoverTip { shown: dndMa.containsMouse; text: dndRow.isOn ? "Ne pas déranger : activé" : "Ne pas déranger : désactivé" }
                }
                // Modes d'écran (seulement avec un écran externe) : Étendre, Externe seul, Portable seul, en icônes.
                Row {
                    visible: Displays.connected
                    anchors.horizontalCenter: parent.horizontalCenter
                    spacing: 10
                    Repeater {
                        model: Displays.connected ? Displays.order : []
                        delegate: Rectangle {
                            id: dtile
                            required property string modelData
                            readonly property bool on: Displays.mode === modelData
                            width: 64; height: 40; radius: 16
                            opacity: Displays.busy ? 0.45 : 1
                            color: on ? Qt.alpha(Dyn.primary, 0.25) : (dtm.containsMouse ? Ui.tileOn : Ui.tileOff)
                            border.width: on ? 1 : 0
                            border.color: Qt.alpha(Dyn.primary, 0.6)
                            Behavior on color { ColorAnimation { duration: Motion.fast } }
                            GlyphIcon { forceMaterial: true; anchors.centerIn: parent; width: 20; height: 20; name: Displays.glyphs[dtile.modelData]; color: dtile.on ? Dyn.primary : Theme.cream; stroke: 1.8 }
                            MouseArea {
                                id: dtm
                                anchors.fill: parent
                                hoverEnabled: true
                                enabled: !Displays.busy
                                cursorShape: Qt.PointingHandCursor
                                onClicked: { Displays.setMode(dtile.modelData); win.showPower = false; win.open = false; }
                            }
                            HoverTip { shown: dtm.containsMouse; text: Displays.labels[dtile.modelData] || "" }
                        }
                    }
                }
            }

            // ── Petite carte d'un bouton du dock : profils d'énergie (bouton énergie) ou modes d'écran (bouton écrans), selon modesView.
            //    Le choix d'écran est temporaire (au prochain branchement HDMI : Étendre) ; sans écran externe, les tuiles d'écran sont grisées.
            Column {
                id: modesPanel
                visible: win.showModes
                opacity: win.showModes ? 1 : 0
                Behavior on opacity { NumberAnimation { duration: Motion.fast } }
                anchors.left: parent.left; anchors.right: parent.right
                anchors.top: parent.top
                anchors.margins: 14
                spacing: 10
                Text { anchors.horizontalCenter: parent.horizontalCenter; text: win.modesView === "energie" ? "Énergie" : "Écrans"; color: Theme.cream; font.family: Theme.font; font.pixelSize: 14; font.weight: Font.Bold }

                // Profil d'énergie
                Text { visible: win.modesView === "energie"; anchors.horizontalCenter: parent.horizontalCenter; text: "Processeur et luminosité de l'écran"; color: Theme.subtle; font.family: Theme.font; font.pixelSize: 11 }
                Row {
                    visible: win.modesView === "energie"
                    anchors.horizontalCenter: parent.horizontalCenter
                    spacing: 8
                    Repeater {
                        model: Energy.order
                        delegate: Rectangle {
                            id: etile
                            required property string modelData
                            readonly property bool on: Energy.profile === modelData
                            width: 109; height: 46; radius: 16
                            color: on ? Qt.alpha(Dyn.primary, 0.25) : (em.containsMouse ? Ui.tileOn : Ui.tileOff)
                            border.width: on ? 1 : 0
                            border.color: Qt.alpha(Dyn.primary, 0.6)
                            Behavior on color { ColorAnimation { duration: Motion.fast } }
                            Row {
                                anchors.centerIn: parent
                                spacing: 8
                                GlyphIcon { forceMaterial: true; anchors.verticalCenter: parent.verticalCenter; width: 18; height: 18; name: Energy.glyphs[etile.modelData]; color: etile.on ? Dyn.primary : Theme.cream; stroke: 1.8 }
                                Text { anchors.verticalCenter: parent.verticalCenter; text: Energy.labels[etile.modelData]; color: etile.on ? Dyn.primary : Theme.cream; font.family: Theme.font; font.pixelSize: 11; font.weight: Font.DemiBold }
                            }
                            MouseArea { id: em; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: { Energy.set(etile.modelData); win.showModes = false; win.open = false; } }
                        }
                    }
                }

                // Écrans
                Text {
                    visible: win.modesView === "ecrans"
                    anchors.horizontalCenter: parent.horizontalCenter
                    text: Displays.busy ? "Application…" : (Displays.external ? "Portable + " + Displays.external.name : "Aucun écran externe branché")
                    color: Theme.subtle; font.family: Theme.font; font.pixelSize: 11
                }
                Grid {
                    visible: win.modesView === "ecrans"
                    anchors.horizontalCenter: parent.horizontalCenter
                    columns: 2
                    spacing: 8
                    Repeater {
                        model: Displays.order
                        delegate: Rectangle {
                            id: tile
                            required property string modelData
                            readonly property bool on: Displays.connected && Displays.mode === modelData
                            width: 168; height: 46; radius: 16
                            opacity: Displays.busy || !Displays.connected ? 0.45 : 1
                            color: on ? Qt.alpha(Dyn.primary, 0.25) : (tm.containsMouse && Displays.connected ? Ui.tileOn : Ui.tileOff)
                            border.width: on ? 1 : 0
                            border.color: Qt.alpha(Dyn.primary, 0.6)
                            Behavior on color { ColorAnimation { duration: Motion.fast } }
                            Row {
                                anchors.centerIn: parent
                                spacing: 10
                                GlyphIcon { forceMaterial: true; anchors.verticalCenter: parent.verticalCenter; width: 18; height: 18; name: Displays.glyphs[tile.modelData]; color: tile.on ? Dyn.primary : Theme.cream; stroke: 1.8 }
                                Text {
                                    anchors.verticalCenter: parent.verticalCenter
                                    width: 112; elide: Text.ElideRight
                                    text: ({ "etendu": "Étendre", "externe-seul": "Externe seul", "interne-seul": "Portable seul" })[tile.modelData]
                                    color: tile.on ? Dyn.primary : Theme.cream
                                    font.family: Theme.font; font.pixelSize: 11; font.weight: Font.DemiBold
                                }
                            }
                            MouseArea {
                                id: tm
                                anchors.fill: parent
                                hoverEnabled: true
                                enabled: Displays.connected && !Displays.busy
                                cursorShape: Qt.PointingHandCursor
                                onClicked: { Displays.setMode(tile.modelData); win.showModes = false; win.open = false; }
                            }
                        }
                    }
                }

                DockPill {
                    visible: win.modesView === "ecrans" && Displays.connected
                    anchors.horizontalCenter: parent.horizontalCenter
                    off: Displays.busy
                    text: "Débrancher l'écran proprement"
                    onClicked: { Displays.unplugSafe(); win.showModes = false; win.open = false; }
                }

                // Profils d'écrans : un clic remet mode, position, fréquence, VRR, volume et luminosités enregistrés.
                Flow {
                    visible: win.modesView === "ecrans" && (Displays.profiles.length > 0 || Displays.connected)
                    width: 344
                    anchors.horizontalCenter: parent.horizontalCenter
                    spacing: 6
                    Text { visible: Displays.profiles.length > 0; width: 344; text: "Profils"; color: Theme.subtle; font.family: Theme.font; font.pixelSize: 11; horizontalAlignment: Text.AlignHCenter }
                    Repeater {
                        model: Displays.profiles
                        delegate: DockPill {
                            required property var modelData
                            required property int index
                            primary: Displays.activeIdx === index
                            off: Displays.busy
                            text: (modelData.auto ? "★ " : "") + modelData.n
                            onClicked: Displays.applyProfile(index)
                        }
                    }
                    DockPill { visible: Displays.profiles.length < 4; text: "+ Enregistrer l'état actuel"; onClicked: Displays.saveProfile(win.volume) }
                }
                Row {
                    visible: win.modesView === "ecrans" && Displays.activeIdx >= 0 && Displays.activeIdx < Displays.profiles.length
                    anchors.horizontalCenter: parent.horizontalCenter
                    spacing: 6
                    DockPill {
                        primary: Displays.profiles[Displays.activeIdx] ? Displays.profiles[Displays.activeIdx].auto === true : false
                        text: primary ? "★ Au branchement : oui" : "Au branchement : non"
                        onClicked: Displays.toggleAuto(Displays.activeIdx)
                    }
                    DockPill { text: "Supprimer"; onClicked: Displays.deleteProfile(Displays.activeIdx) }
                }

                // Fond d'écran : un fond propre à chaque écran (survolez un fond dans le sélecteur : petites cases d'écran), ou le même partout.
                Row {
                    visible: win.modesView === "ecrans" && Displays.connected
                    anchors.horizontalCenter: parent.horizontalCenter
                    spacing: 6
                    DockPill { text: "Choisir les fonds…"; onClicked: { Displays.pickWallpaper(); win.showModes = false; win.open = false; } }
                    DockPill { text: "Même fond partout"; onClicked: Displays.sameWallpaperEverywhere() }
                }
                // Position de l'écran externe (mode Étendre) : retenue pour CET écran, réappliquée à chaque branchement.
                Row {
                    visible: win.modesView === "ecrans" && Displays.connected && Displays.mode === "etendu"
                    anchors.horizontalCenter: parent.horizontalCenter
                    spacing: 6
                    Text { anchors.verticalCenter: parent.verticalCenter; text: "Position"; color: Theme.subtle; font.family: Theme.font; font.pixelSize: 11; width: 62 }
                    DockPill { primary: Displays.pos === "left"; text: "À gauche"; onClicked: Displays.setPos("left") }
                    DockPill { primary: Displays.pos === "right"; text: "À droite"; onClicked: Displays.setPos("right") }
                    DockPill { primary: Displays.pos === "above"; text: "Au-dessus"; onClicked: Displays.setPos("above") }
                }
                // Fréquence (si l'écran en propose plusieurs à sa définition) et synchro adaptative (VRR).
                Row {
                    visible: win.modesView === "ecrans" && Displays.connected && Displays.rates.length > 1
                    anchors.horizontalCenter: parent.horizontalCenter
                    spacing: 6
                    Text { anchors.verticalCenter: parent.verticalCenter; text: "Fréquence"; color: Theme.subtle; font.family: Theme.font; font.pixelSize: 11; width: 62 }
                    Repeater {
                        model: Displays.rates.slice(0, 4)
                        delegate: DockPill { required property int modelData; primary: Displays.refreshNow === modelData; text: modelData + " Hz"; onClicked: Displays.setRefresh(modelData) }
                    }
                }
                Row {
                    visible: win.modesView === "ecrans" && Displays.connected
                    anchors.horizontalCenter: parent.horizontalCenter
                    spacing: 6
                    DockPill { primary: Displays.vrrNow; text: Displays.vrrNow ? "Synchro adaptative : oui" : "Synchro adaptative : non"; onClicked: Displays.setVrr(!Displays.vrrNow) }
                    DockPill { primary: Displays.audioAuto; text: Displays.audioAuto ? "Son HDMI auto : oui" : "Son HDMI auto : non"; onClicked: Displays.setAudioAuto(!Displays.audioAuto) }
                }
            }

            // ── Mode nuit : interrupteur, programmation, intensité du rouge et horaires (mêmes fonctions que le panneau de l'île).
            Column {
                id: nightPanel
                visible: win.showNight
                opacity: win.showNight ? 1 : 0
                Behavior on opacity { NumberAnimation { duration: Motion.fast } }
                anchors.left: parent.left; anchors.right: parent.right
                anchors.top: parent.top
                anchors.margins: 14
                spacing: 10

                Row {
                    anchors.horizontalCenter: parent.horizontalCenter
                    spacing: 9
                    GlyphIcon { forceMaterial: true; anchors.verticalCenter: parent.verticalCenter; width: 20; height: 20; name: "moon"; color: win.nightOn ? Dyn.primary : Theme.cream; stroke: 1.8 }
                    Text {
                        anchors.verticalCenter: parent.verticalCenter
                        text: "Mode nuit · " + (win.nightOn ? "actif" : "inactif")
                        color: Theme.cream; font.family: Theme.font; font.pixelSize: 14; font.weight: Font.Bold
                    }
                }
                // Maintenant (bascule manuelle, mémorisée jusqu'au prochain changement de la programmation) · programmation
                Row {
                    anchors.horizontalCenter: parent.horizontalCenter
                    spacing: 8
                    DockPill { primary: win.nightOn; text: win.nightOn ? "Éteindre maintenant" : "Allumer maintenant"; onClicked: NightLight.toggleNow() }
                    DockPill { primary: Flags.nightLightMode === "scheduled"; text: Flags.nightLightMode === "scheduled" ? "Programmé" : "Non programmé"; onClicked: NightLight.setMode(Flags.nightLightMode === "scheduled" ? "off" : "scheduled") }
                }
                // Intensité du rouge : 6000 K (neutre) → 2200 K ; aperçu en direct pendant le glissement, enregistrée au relâchement.
                Column {
                    width: parent.width
                    spacing: 5
                    Row {
                        width: parent.width
                        Text { width: parent.width / 2; text: "Intensité du rouge"; color: Theme.subtle; font.family: Theme.font; font.pixelSize: 11 }
                        Text { width: parent.width / 2; horizontalAlignment: Text.AlignRight; text: nightSlider.temp + " K"; color: Theme.cream; font.family: Theme.font; font.pixelSize: 11; font.weight: Font.DemiBold }
                    }
                    Item {
                        id: nightSlider
                        width: parent.width
                        height: 22
                        property real dragLevel: -1
                        readonly property real level: dragLevel >= 0 ? dragLevel : Math.max(0, Math.min(1, (6000 - Flags.nightLightTemp) / 3800))
                        readonly property int temp: Math.round(6000 - level * 3800)
                        Rectangle { id: nsTrack; anchors.verticalCenter: parent.verticalCenter; width: parent.width; height: 10; radius: 4; color: Ui.tileOff }
                        Rectangle { anchors.verticalCenter: parent.verticalCenter; width: Math.max(10, nightSlider.level * parent.width); height: 10; radius: 4; color: Dyn.primary }
                        Rectangle { anchors.verticalCenter: parent.verticalCenter; x: Math.max(0, Math.min(parent.width - 6, nightSlider.level * parent.width - 3)); width: 6; height: 20; radius: 3; color: Theme.cream }
                        MouseArea {
                            anchors.fill: parent
                            anchors.topMargin: -6; anchors.bottomMargin: -6
                            cursorShape: Qt.PointingHandCursor
                            function setFrom(x) {
                                nightSlider.dragLevel = Math.max(0, Math.min(1, x / width));
                                if (win.nightOn) Quickshell.execDetached(["hyprctl", "hyprsunset", "temperature", String(nightSlider.temp)]);
                            }
                            onPressed: (m) => setFrom(m.x)
                            onPositionChanged: (m) => { if (pressed) setFrom(m.x); }
                            onReleased: { NightLight.setTemp(nightSlider.temp); nightSlider.dragLevel = -1; }
                            onCanceled: nightSlider.dragLevel = -1
                        }
                    }
                }
                // Horaires de la programmation (pas de 15 min) : allumage et extinction.
                Row {
                    anchors.horizontalCenter: parent.horizontalCenter
                    spacing: 18
                    Repeater {
                        model: [0, 1]
                        delegate: Row {
                            id: nsRow
                            required property int modelData
                            readonly property int minutes: modelData === 0 ? Flags.nightLightOnMin : Flags.nightLightOffMin
                            function edit(v) { if (modelData === 0) NightLight.setOnMin(v); else NightLight.setOffMin(v); }
                            spacing: 6
                            Text { anchors.verticalCenter: parent.verticalCenter; text: nsRow.modelData === 0 ? "Allumage" : "Extinction"; color: Theme.subtle; font.family: Theme.font; font.pixelSize: 11 }
                            DockPill { width: 28; text: "−"; onClicked: nsRow.edit((nsRow.minutes + 1440 - 15) % 1440) }
                            Text { anchors.verticalCenter: parent.verticalCenter; width: 40; horizontalAlignment: Text.AlignHCenter; text: NightLight.hhmm(nsRow.minutes); color: Theme.cream; font.family: Theme.font; font.pixelSize: 12; font.weight: Font.DemiBold }
                            DockPill { width: 28; text: "+"; onClicked: nsRow.edit((nsRow.minutes + 15) % 1440) }
                        }
                    }
                }
            }

            // ── Applis en arrière-plan : la liste des icônes de la zone de notification, chacune avec un arrêt propre (SIGTERM).
            Column {
                id: trayPanel
                visible: win.showTray
                opacity: win.showTray ? 1 : 0
                Behavior on opacity { NumberAnimation { duration: Motion.fast } }
                anchors.left: parent.left; anchors.right: parent.right
                anchors.top: parent.top
                anchors.margins: 14
                spacing: 8
                Text { anchors.horizontalCenter: parent.horizontalCenter; text: "Applis en arrière-plan"; color: Theme.cream; font.family: Theme.font; font.pixelSize: 14; font.weight: Font.Bold }
                Repeater {
                    model: win.trayList
                    delegate: Item {
                        id: trRow
                        required property var modelData
                        width: trayPanel.width
                        height: 34
                        Image {
                            id: trIcon
                            anchors.left: parent.left; anchors.verticalCenter: parent.verticalCenter
                            width: 22; height: 22
                            source: trRow.modelData.icon
                            sourceSize.width: 44; sourceSize.height: 44
                            fillMode: Image.PreserveAspectFit
                            asynchronous: true
                        }
                        MouseArea {
                            anchors.left: parent.left; anchors.right: trQuit.left; anchors.rightMargin: 6
                            anchors.top: parent.top; anchors.bottom: parent.bottom
                            cursorShape: Qt.PointingHandCursor
                            onClicked: { trRow.modelData.activate(); win.showTray = false; win.kbOpen = false; win.open = false; }
                        }
                        Text {
                            anchors.left: trIcon.right; anchors.leftMargin: 10
                            anchors.right: trQuit.left; anchors.rightMargin: 10
                            anchors.verticalCenter: parent.verticalCenter
                            text: win.trayName(trRow.modelData)
                            elide: Text.ElideRight
                            color: Theme.cream; font.family: Theme.font; font.pixelSize: 13; font.weight: Font.DemiBold
                        }
                        DockPill {
                            id: trQuit
                            anchors.right: parent.right; anchors.verticalCenter: parent.verticalCenter
                            text: "Quitter"
                            onClicked: Quickshell.execDetached([Quickshell.env("HOME") + "/.config/Scripts/system/ile/tray-quit.sh", String(trRow.modelData.id || "")])
                        }
                    }
                }
            }

            Item {
                id: row
                implicitWidth: win.rowW
                implicitHeight: 40
                visible: opacity > 0.01
                opacity: win.panelOpen ? 0 : 1
                Behavior on opacity { NumberAnimation { duration: Motion.fast } }
                anchors.bottom: parent.bottom
                anchors.bottomMargin: 8
                // Centrée : quand la carte s'élargit (curseurs), les boutons ne bougent pas sous la souris (sinon le survol sautait en boucle).
                anchors.horizontalCenter: parent.horizontalCenter

                DockButton {
                    key: "moon"
                    glyph: "moon"
                    tint: win.nightOn ? Dyn.primary : Theme.cream
                    active: win.nightOn
                    tip: win.nightOn ? "Mode nuit : actif · clic : désactiver · clic droit : réglages" : "Mode nuit : inactif · clic : activer · clic droit : réglages"
                    onActivated: NightLight.toggleNow()
                    onSecondary: win.showNight = true
                }
                DockButton {
                    key: "power"
                    glyph: "shutdown"
                    tint: (win.showPower || Flags.keepAwake) ? Dyn.primary : Theme.cream
                    active: win.showPower || Flags.keepAwake
                    tip: Flags.keepAwake ? "Alimentation · mode veille actif (pas de verrouillage)" : "Alimentation · Super+Échap"
                    onActivated: win.showPower = !win.showPower
                }
                // Énergie : l'icône montre le profil actuel ; un clic ouvre la petite carte des trois profils.
                DockButton {
                    key: "energie"
                    glyph: Energy.glyphs[Energy.profile] || "gauge"
                    tint: win.showModes && win.modesView === "energie" ? Dyn.primary : Theme.cream
                    active: win.showModes && win.modesView === "energie"
                    tip: "Énergie : " + (Energy.labels[Energy.profile] || "") + " · clic : changer de profil"
                    onActivated: win.openModes("energie")
                }
                // Écrans : l'icône montre le mode actuel ; un clic ouvre la petite carte des quatre modes (toujours visible ; grisée sans écran externe).
                DockButton {
                    key: "ecrans"
                    glyph: Displays.glyphs[Displays.mode] || "monitor"
                    tint: win.showModes && win.modesView === "ecrans" ? Dyn.primary : Theme.cream
                    active: win.showModes && win.modesView === "ecrans"
                    tip: Displays.connected ? "Écrans : " + (Displays.labels[Displays.mode] || "") + " · clic : changer de mode · Super+Maj+P" : "Écrans : aucun écran externe branché"
                    onActivated: win.openModes("ecrans")
                }
                // Terminal : un clic ouvre un nouveau terminal (kitty).
                DockButton {
                    key: "terminal"
                    glyph: "terminal"
                    tip: "Terminal · Super+Entrée"
                    onActivated: { Quickshell.execDetached(["kitty"]); win.open = false; }
                }
                // Presse-papier : un clic ouvre l'historique de l'île (même surface que Super+C).
                DockButton {
                    key: "clipboard"
                    glyph: "clipboard"
                    tip: "Presse-papier · Super+C"
                    onActivated: {
                        Quickshell.execDetached(["qs", "-p", win.home + "/.config/quickshell/dynamique-island", "ipc", "call", "dynamique-island", "clipboard", ""]);
                        win.open = false;
                    }
                }
                // Capture et enregistrement : clic = sélecteur de capture (Zone / Fenêtre / Écran / Texte) ; clic droit = enregistrer l'écran.
                // Pendant un enregistrement : témoin rouge, durée dans l'info-bulle, clic = arrêter.
                DockButton {
                    key: "capture"
                    glyph: ScreenRec.recording ? "record" : "camera"
                    tint: ScreenRec.recording ? Theme.stateBad : Theme.cream
                    active: ScreenRec.recording
                    alert: ScreenRec.recording
                    tip: ScreenRec.recording
                        ? "Enregistrement " + Math.floor(ScreenRec.elapsed / 60) + ":" + ("0" + (ScreenRec.elapsed % 60)).slice(-2) + " · clic : arrêter"
                        : "Capture d'écran · Impr. écran · clic droit : enregistrer l'écran"
                    onActivated: {
                        if (ScreenRec.recording) ScreenRec.stop();
                        else Quickshell.execDetached([win.home + "/.config/Scripts/system/ile/hyprquickshot-launch.sh"]);
                        win.open = false;
                    }
                    onSecondary: {
                        if (!ScreenRec.recording)
                            Quickshell.execDetached(["qs", "-p", win.home + "/.config/quickshell/dynamique-island", "ipc", "call", "dynamique-island", "quickRecord", ""]);
                        win.open = false;
                    }
                }
                // PhoneBox (panneau du téléphone) à la demande : le service ne démarre plus avec la session ; allumé = agent lancé.
                DockButton {
                    key: "phonebox"
                    glyph: "phone"
                    tint: win.phoneboxOn ? Dyn.primary : Theme.cream
                    active: win.phoneboxOn
                    tip: win.phoneboxOn ? "PhoneBox : actif · clic : arrêter" : "PhoneBox : arrêté · clic : démarrer le panneau du téléphone"
                    onActivated: {
                        win.phoneboxOn = !win.phoneboxOn;
                        pbToggle.command = ["systemctl", "--user", win.phoneboxOn ? "start" : "stop", "phonebox.service"];
                        pbToggle.running = true;
                    }
                }
                DockButton {
                    key: "tray"
                    glyph: "tray"
                    icons: win.trayList.map(function (it) { return it.icon; })
                    tint: win.showTray ? Dyn.primary : Theme.cream
                    active: win.showTray
                    tip: "Applis en arrière-plan · " + win.trayList.map(function (it) { return win.trayName(it); }).join(", ")
                    onActivated: win.showTray = !win.showTray
                }
                // Mises à jour système : logo Arch, pastille du nombre ; clic = carte Mises à jour de l'île (validation YubiKey ensuite).
                // Lanceurs personnalisés (Réglages › Dock › Lanceurs) : un clic exécute la commande.
                Repeater {
                    model: win.customs
                    delegate: DockButton {
                        required property var modelData
                        key: "c:" + modelData.id
                        glyph: modelData.icon || "grid"
                        tip: modelData.name || modelData.cmd
                        onActivated: { Quickshell.execDetached(["sh", "-c", String(modelData.cmd || "")]); win.open = false; }
                    }
                }
                // Deux logos : système (logo Arch, menu « Système et sauvegardes », pastille = paquets en attente) et
                // homelab (grille de services, pastille = paquets en attente sur les serveurs). Chacun a son bouton « Vérifier » dans sa carte.
                DockTriple {
                    key: "maj"
                    glyphs: ["arch", "server"]
                    alerts: [false, !SshKeys.allLoaded]
                    badges: [Updates.known ? Updates.count : 0, Homelab.checkedTs.length > 0 ? Homelab.pending + Homelab.images + (Homelab.pve ? Homelab.pve.pending : 0) : 0]
                    cur: ArchMenu.open ? 0 : (win.showHomelab ? 1 : -1)
                    tips: ["Système, sauvegardes et mises à jour" + (Updates.known && Updates.count > 0 ? " · " + Updates.count + " paquets" : ""),
                           (SshKeys.allLoaded ? "" : SshKeys.missing + (SshKeys.missing > 1 ? " clés SSH à déverrouiller (clic : saisir les phrases) · " : " clé SSH à déverrouiller (clic : saisir la phrase) · "))
                               + "Homelab : services et mises à jour · Super+Maj+H" + (Homelab.pending > 0 ? " · " + Homelab.pending + " paquets en attente" : "") + (Homelab.images > 0 ? " · " + Homelab.images + (Homelab.images > 1 ? " images Docker" : " image Docker") : "") + (Homelab.pve && Homelab.pve.pending > 0 ? " · hôte Proxmox : " + Homelab.pve.pending + " paquets" : "") + (HomepageStatus.loaded && win.hlOffline.length > 0 ? " · " + win.hlOffline.length + " hors ligne" : "")
                               + (Homelab.down > 0 ? " · " + Homelab.down + " serveur" + (Homelab.down > 1 ? "s" : "") + " injoignable" + (Homelab.down > 1 ? "s" : "") : "")]
                    onPicked: (i) => {
                        if (i === 0) { ArchMenu.toggle(win.screen ? win.screen.name : ""); win.open = false; }
                        else if (!SshKeys.allLoaded && !SshKeys.asking) { SshKeys.ask(); win.open = false; }
                        else win.showHomelab = !win.showHomelab;
                    }
                }
                // Menu « … » : Terminal, presse-papier, capture et lanceurs perso (voir moreEntries).
                DockButton {
                    key: "more"
                    glyph: "more"
                    tint: win.showMore ? Dyn.primary : Theme.cream
                    active: win.showMore
                    tip: "Plus · " + win.moreEntries.map(function (e) { return e.name; }).join(", ")
                    onActivated: win.showMore = !win.showMore
                }
                // Mode cours : un clic active (sans mot de passe) ; pour en sortir, le mot de passe de la session est demandé.
                DockButton {
                    key: "cours"
                    // Icône dynamique : maison en mode normal, école en mode cours.
                    glyph: Cours.active ? "school" : "home"
                    tint: Cours.active ? Dyn.primary : Theme.cream
                    active: Cours.active
                    tip: !Cours.installed ? "Mode cours : pas installé (voir cours/root/install-root.sh)"
                        : Cours.busy ? "Mode cours : en cours…"
                        : Cours.active ? "Mode cours : actif · clic : repasser en normal (mot de passe + YubiKey)"
                        : "Mode cours : inactif · clic : activer (seuls les profils Cours restent accessibles)"
                    onActivated: { Cours.toggle(); win.open = false; }
                }
            }
        }
    }
}
