// Fenêtre de l'île sur un écran (une par écran, créée par le Variants de shell.qml) : l'île elle-même (Pill), les zones
// cliquables et de saisie, le masque qui referme une surface au clic à côté, l'OSD et le niveau latéral. Sortie de shell.qml
// le 23/12/2026 telle quelle ; `shell` = la racine de shell.qml (ShellRoot), dont les propriétés et fonctions étaient
// appelées `root.` quand ce bloc y vivait.
import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import Quickshell.Hyprland
import ".."
import "../Singletons"
import "../surfaces"

PanelWindow {
    id: overlay
    /** Racine de shell.qml (ShellRoot). */
    required property var shell
    required property var modelData
    readonly property real s: modelData ? (modelData.height / 1080) * Flags.scaleFor(modelData.name) : 1
    readonly property real topGap: 8 * Flags.gapFor(modelData ? modelData.name : "") * s
    /** Île en bas de l'écran (Flags.islandEdge) : elle s'ancre en bas et grandit vers le haut. */
    readonly property bool atBottom: Flags.islandEdge === "bottom"
    readonly property string surface: shell.openMon === modelData.name ? shell.openSurface : ""
    readonly property bool surfaceOpen: surface.length > 0
    /** Batterie critique (15/10/5/3%, voir shell.battCheck) : même
     *  carte centrée persistante que l'alerte Samba, pas un toast qui
     *  disparaîtrait avant d'être vu. */
    readonly property bool battAlertShown: Battery.present && Battery.discharging
        && Battery.pct <= 15 && !shell.battAlertDismissed && shell.battAlertMon === modelData.name
    /** Carte de test de débit, voir shell.netTestMon. */
    readonly property bool netTestShown: shell.netTestMon === modelData.name
    /** Vue d'ensemble des fenêtres par bureau, voir shell.overviewMon. */
    readonly property bool overviewShown: shell.overviewMon === modelData.name
    readonly property bool overviewSurface: shell.openMon === modelData.name && shell.openSurface === "overview"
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
        if (shell.openMon === modelData.name) shell.close();
        if (shell.peekMon === modelData.name) shell.peekMon = "";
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
                    shell.battAlertDismissed = true;
            } else if (overlay.netTestShown) {
                var nt = netTestCard.mapToItem(overlay.contentItem, 0, 0);
                var inNetTest = mouse.x >= nt.x && mouse.x <= nt.x + netTestCard.width
                    && mouse.y >= nt.y && mouse.y <= nt.y + netTestCard.height;
                if (!inNetTest)
                    shell.closeNetTest();
            } else if (overlay.overviewShown) {
                var ov = overviewCard.mapToItem(overlay.contentItem, 0, 0);
                var inOverview = mouse.x >= ov.x && mouse.x <= ov.x + overviewCard.width
                    && mouse.y >= ov.y && mouse.y <= ov.y + overviewCard.height;
                if (!inOverview)
                    shell.closeOverview();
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
                            /** shell.wifiCardMon plutôt que pill.wifiCardForced
                             *  directement : wifiCardForced est un binding
                             *  (voir Pill { wifiCardForced: shell.wifiCardMon
                             *  === ... }) — l'écraser ici le cassait pour de
                             *  bon (QML détache le binding dès qu'on assigne
                             *  la propriété à la main), donc Mod+Alt+N ne
                             *  rouvrait/refermait plus jamais après un premier
                             *  clic dehors : c'était le bug "carte parfois
                             *  impossible à fermer". Repasser par la source
                             *  laisse le binding vivant. */
                            shell.wifiCardMon = "";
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
                    shell.close();
                else if (mouse.y <= pillRegion.y + 40 * pill.s)
                    pill.surfaceBack();
            } else {
                pill.pinned = false;
                shell.peekMon = "";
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
        /** Chiffre d'une touche, 1 à 9 et 10 pour le 0 ; 0 = autre touche. Lu par position (codes 10 à 19) : en AZERTY, la rangée du
         *  haut donne & é " ' ( … sans Maj. Pavé numérique : par la touche. */
        function digit(e) {
            if (e.nativeScanCode >= 10 && e.nativeScanCode <= 19) return e.nativeScanCode - 9;
            if (e.key >= Qt.Key_0 && e.key <= Qt.Key_9) return e.key === Qt.Key_0 ? 10 : e.key - Qt.Key_0;
            return 0;
        }
        Keys.onEscapePressed: {
            if (overlay.overviewSurface && pill.surfaceItem("overview") && pill.surfaceItem("overview").ov.cancel()) {
                // le choix de disposition d'un bureau vient de se refermer
            } else if (pill.wallpaperMenuOpen) {
                pill.wallpaperMenuClose();
            } else if (pill.quickChoosing) {
                ScreenRec.quickChoosing = false;
            } else if (overlay.battAlertShown) {
                shell.battAlertDismissed = true;
            } else if (overlay.netTestShown) {
                shell.closeNetTest();
            } else if (overlay.overviewShown) {
                shell.closeOverview();
            } else if (!overlay.surfaceOpen && pill.wifiCardView !== "") {
                pill.subViewBack();
            } else if (pill.archMenuHere && !overlay.surfaceOpen) {
                ArchMenu.hide();
            } else {
                shell.close();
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
            else if (pill.dispositionOpen) { Dispositions.move(-1); e.accepted = true; }
            else if (pill.recorderOpen) { e.accepted = pill.recorderStep(-5); }
            else if (pill.settingsLike || pill.subSettingsLike) { pill.settingsAdjust(-1); e.accepted = true; }
        }
        Keys.onRightPressed: (e) => {
            if (pill.wallpaperMenuOpen) { e.accepted = true; }
            else if (pill.mixerOpen) { pill.mixerFocusMove(1); e.accepted = true; }
            else if (pill.wallpaperOpen) { pill.wallpaperMove(1); e.accepted = true; }
            else if (pill.powerOpen) { pill.powerMove(1); e.accepted = true; }
            else if (pill.dispositionOpen) { Dispositions.move(1); e.accepted = true; }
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
            // Vue d'ensemble ouverte : un chiffre va au bureau (0 = bureau 10), Maj+chiffre y envoie la fenêtre choisie.
            var chiffre = focusScope.digit(e);
            if (overlay.overviewSurface && chiffre > 0 && pill.surfaceItem("overview")) {
                if (!e.isAutoRepeat) {
                    if (e.modifiers & Qt.ShiftModifier) pill.surfaceItem("overview").ov.sendSelected(chiffre);
                    else pill.surfaceItem("overview").ov.focusWorkspace(chiffre);
                }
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
             * que les chiffres juste au-dessus, qui marche
             * précisément parce qu'il vit ici et pas dans l'item
             * chargé. L'item expose moveSelection / activateSelected /
             * closeSelectedTile / sendSelected / focusWorkspace / cancel.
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
            // Sélecteur de disposition (Super+Y) : 1 à 5 choisit, Y ou Tab avance, Entrée valide.
            if (pill.dispositionOpen && pill.surfaceItem("disposition")) {
                var dispo = pill.surfaceItem("disposition");
                if (chiffre >= 1 && chiffre <= 5) { if (!e.isAutoRepeat) dispo.pick(chiffre - 1); e.accepted = true; return; }
                if (e.key === Qt.Key_Y || e.key === Qt.Key_Tab) { dispo.move(1); e.accepted = true; return; }
                if (e.key === Qt.Key_Return || e.key === Qt.Key_Enter || e.key === Qt.Key_Space) {
                    if (!e.isAutoRepeat) dispo.activate();
                    e.accepted = true;
                    return;
                }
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
            dragging: shell.gestureDragging && shell.gestureMon === overlay.modelData.name
            dragP: shell.gestureMon === overlay.modelData.name ? shell.gestureP : -1
            forcePinned: shell.peekMon === overlay.modelData.name
            fullscreenMon: overlay.monFullscreen
            wifiCardForced: shell.wifiCardMon === overlay.modelData.name
            wifiCardViewReq: shell.wifiCardMon === overlay.modelData.name ? shell.wifiCardViewReq : ""
            jellyOffer: shell.jellyOfferMon === overlay.modelData.name ? shell.jellyOfferFiles : []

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

            onRequestSurface: (name) => shell.toggleSurface(overlay.modelData.name, name)
            onRequestNetTestCard: shell.toggleNetTest(overlay.modelData.name)
            onRequestClose: shell.close()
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
         * Batterie critique (voir shell.battCheck, seuils 15/10/5/3%) :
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
                    onClicked: shell.battAlertDismissed = true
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
                    onRequestClose: shell.closeNetTest()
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
                    onRequestClose: shell.closeOverview()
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
