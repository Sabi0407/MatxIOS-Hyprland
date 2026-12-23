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
import "../Singletons"

/**
 * Bulles de l'île (sorti de Pill.qml) : chaîne de droite (réseau saturé, téléchargements, torrents, copies,
 * extraction, partage d'écran, sauvegarde), pile repliée, débit Internet, et qui regarde Jellyfin à gauche — avec leur
 * placement (flow*, stack*). Posé dans Pill à (0, 0) et à sa taille : les coordonnées des bulles restent celles de l'île.
 * `pill` = l'île (lecture de s, x, stripBar…) ; les membres utilisés par Pill y sont relayés (alias / fonctions).
 */
Item {
    id: root

    required property var host
    readonly property var pill: host

    // ── Bulles lues par Pill.qml (positions, masque d'entrée)
    readonly property var copyBubbleItem: copyBubble
    readonly property var dlBubbleItem: dlBubble
    readonly property var extractBubbleItem: extractBubble
    readonly property var netSpeedBubbleItem: netSpeedBubble
    readonly property var stackBubbleItem: stackBubble
    readonly property var torBubbleItem: torBubble
    readonly property var watchBubbleItem: watchBubble

    /** Bord gauche occupé par la capsule média (0 : aucune). */
    readonly property real leftUsed: Math.min(0,
        pill.mediaBubbleItem.shown ? pill.mediaBubbleItem.anchorX : 0)
    /** Qui regarde Jellyfin : à gauche de tout le reste, se déplie au survol. */
    WatchBubble {
        id: watchBubble
        s: pill.s
        restH: pill.restH
        shown: !pill.fullscreenMon && JellyWatch.count > 0 && !pill.stripBar
        x: (root.leftUsed < 0 ? root.leftUsed - 12 * pill.s : -20 * pill.s - pill.stripLeftW) - width
    }

    /** Chaîne de droite : wifi → réseau saturé → enregistrement → partage
     *  d'écran ; chaque capsule se cale après la précédente
     *  visible. */
    readonly property real rEndWifi: pill.netAttached ? netSpeedBubble.x + netSpeedBubble.width + 11 * pill.s
        : pill.wifiBubbleItem.shown ? pill.wifiBubbleItem.x + pill.wifiBubbleItem.width + 9 * pill.s : pill.width
    NetHogBubble {
        id: hogBubble
        s: pill.s
        restH: pill.restH
        shown: !pill.fullscreenMon && NetHogs.show && !ScreenShare.active
        x: root.rEndWifi + 12 * pill.s
    }
    readonly property real rEndHog: hogBubble.shown ? hogBubble.x + hogBubble.width : rEndWifi
    /** Téléchargement du navigateur : en cours, puis actions à la fin. */
    DownloadBubble {
        id: dlBubble
        keepOnHide: true
        masked: pill.xferMasked
        s: pill.s
        restH: pill.restH
        shown: root.stackShows("dl")
        x: root.stacked ? root.stackColX : root.flowX("dl")
        row: root.stacked ? root.flowRow("stack") : root.flowRow("dl")
        dy: root.stackDy("dl")
        onSendToJellyfin: (path) => { pill.jellyDropFiles = [path]; pill.jellyChooserOpen = true; }
    }
    /** Torrents qBittorrent : en cours (pause / reprise au survol), puis terminé. */
    TorrentBubble {
        id: torBubble
        keepOnHide: true
        masked: pill.xferMasked
        s: pill.s
        restH: pill.restH
        shown: root.stackShows("tor")
        x: Math.round(root.stacked ? root.stackColX : root.flowX("tor"))
        row: root.stacked ? root.flowRow("stack") : root.flowRow("tor")
        dy: root.stackDy("tor")
    }
    /** Copie rsync suivie (Copies) : progression, puis terminée / échec. */
    CopyBubble {
        id: copyBubble
        keepOnHide: true
        masked: pill.xferMasked
        s: pill.s
        restH: pill.restH
        shown: root.stackShows("copy")
        x: root.stacked ? root.stackColX : root.flowX("copy")
        row: root.stacked ? root.flowRow("stack") : root.flowRow("copy")
        dy: root.stackDy("copy")
    }
    /** Extraction d'archive en cours (Thunar → Extraire ici) : disparaît à la fin. */
    ExtractBubble {
        id: extractBubble
        keepOnHide: true
        masked: pill.xferMasked
        s: pill.s
        restH: pill.restH
        shown: !pill.fullscreenMon && root.dlShowFace && Archiver.running && Archiver.lastExtract && pill.monFocusedOrOnly
        x: root.flowX("extract")
        row: root.flowRow("extract")
        onOpenWindow: Quickshell.execDetached(["qs", "-p", Quickshell.env("HOME") + "/.config/quickshell/dynamique-island",
            "ipc", "call", "dynamique-island", "extractWindow"])
    }
    ShareBubble {
        id: shareBubble
        s: pill.s
        restH: pill.restH
        shown: !pill.fullscreenMon && ScreenShare.active
        x: root.flowX("share")
        row: root.flowRow("share")
    }
    /** Transferts (Complet) : bulle ronde à anneau, à la place du texte qui allongeait l'île. */
    XferBubble {
        id: xferBubble
        bigger: true
        keepOnHide: true
        masked: pill.xferMasked
        s: pill.s
        restH: pill.restH
        shown: root.stackShows("xfer")
        x: Math.round(root.stacked ? root.stackColX : root.flowX("xfer"))
        row: root.stacked ? root.flowRow("stack") : root.flowRow("xfer")
        dy: root.stackDy("xfer")
    }
    /** Bubble : mode nuit / Ne pas déranger. */
    StatusBubble {
        id: statusBubble
        s: pill.s
        restH: pill.restH
        shown: !pill.fullscreenMon && !pill.v2 && !pill.stripBar && (NightLight.warmNow || Flags.dnd)
        x: root.flowX("status")
        row: root.flowRow("status")
    }
    /** Bubble : micro / caméra utilisés. */
    PrivacyBubble {
        id: privacyBubble
        s: pill.s
        restH: pill.restH
        shown: !pill.fullscreenMon && !pill.v2 && !pill.stripBar && (MicUse.active || Camera.inUse)
        x: root.flowX("privacy")
        row: root.flowRow("privacy")
    }
    // La progression des mises à jour n'est plus une bulle de l'île : elle apparaît comme une notification (barre de progression), voir island-update.sh.
    /** Rappel : pas de sauvegarde USB réussie depuis 7 jours. */
    BackupBubble {
        id: backupBubble
        s: pill.s
        restH: pill.restH
        shown: root.stackShows("backup")
        x: Math.round(root.stacked ? root.stackColX : root.flowX("backup"))
        row: root.stacked ? root.flowRow("stack") : root.flowRow("backup")
        dy: root.stackDy("backup")
        /** Lance la sauvegarde : la question « Sauvegarder … ? » s'ouvre dans l'île (backup-usb.sh, sans terminal), puis la progression. */
        onActivated: {
            if (BackupUsb.running || BackupUsb.confirmPending) return;
            if (!BackupUsb.present) {
                Quickshell.execDetached(["notify-send", "-a", "Sauvegarde USB", "Clé absente", "Branche la clé « Usb » puis recommence."]);
                return;
            }
            if (UsbKey.locked) { UsbKey.ask(); return; }
            Quickshell.execDetached([Quickshell.env("HOME") + "/.config/Scripts/system/sauvegarde/backup-usb.sh"]);
        }
    }
    /** Tâches (GitHub, clé USB, mises à jour, homelab) : 10 s à la place de l'heure (témoin de ArchMenu), puis cette bulle. */
    TaskBubble {
        id: taskBubble
        pill: root.pill
        bigger: true
        s: pill.s
        restH: pill.restH
        // Tiroir : si une autre bulle est déjà là, elle n'apparaît qu'une fois la pile formée, dans le tiroir ouvert (peek),
        // en volant depuis le centre de l'île ; sinon seule, à sa place. Jamais d'aller-retour entre les deux.
        shown: root.taskActive && (root.stackWanted ? (root.stacked && (root.stackOpen || ArchMenu.justMoved))
                                                    : (!root.stacked || root.stackOpen))
        x: Math.round(root.stacked ? root.stackColX : root.flowX("task"))
        row: root.stacked ? root.flowRow("stack") : root.flowRow("task")
        dy: root.stackDy("task")
    }
    /** Fin de la chaîne de droite (masque d'entrée, voir inputPadRight). */

    /**
     * ── Pile d'activités ─────────────────────────────────────────────────
     * Les transferts (navigateur, torrents, export Telegram, copie) et le rappel
     * de sauvegarde fusionnent dans StackBubble dès qu'il y a 2 bulles de la pile
     * (avant : 3 bulles au total) : une capsule compacte avec le nombre d'activités. Au survol de la pile, les vraies bulles se
     * déploient en éventail dessous (stackOpen) et se replient ensuite.
     */
    /** Barre fine + panneau des téléchargements : plus de bulle dans la barre (le panneau du bord gauche la remplace). */
    readonly property bool dlPanelOn: Flags.dlPanel && Flags.mainDisplay === "stripmin"
    /** Téléchargements et torrents : visibles dans l'île en Épuré et en Dynamic V2, pas en Barre fine. */
    readonly property bool dlShowFace: !Flags.xferIsland   // transferts dans l'île (nom · % · minutes) : plus de bulle ; la bulle ne revient que si on coupe l'option
    readonly property bool dlActive: !pill.fullscreenMon && dlShowFace && (Downloads.busy || Downloads.done !== null || Downloads.failed !== null) && pill.monFocusedOrOnly
    readonly property bool torActive: !pill.fullscreenMon && dlShowFace && (Torrents.busy || Torrents.done !== null) && pill.monFocusedOrOnly
    readonly property bool copyActive: !pill.fullscreenMon && dlShowFace && Copies.shown && pill.monFocusedOrOnly
    /** Rappel « pas de sauvegarde depuis 7 jours » : fait partie de la pile (et non d'un transfert). */
    readonly property bool backupActive: !pill.fullscreenMon && !dlPanelOn && !pill.v2 && BackupUsb.ageDays >= 7 && !BackupUsb.running && pill.monFocusedOrOnly
    /** Tâche (GitHub, clé USB, MAJ, homelab) passée dans sa bulle, et bulle ronde des transferts : elles entrent aussi dans
     *  la pile (tiroir), sinon avec « Transferts dans l'île » la pile ne se formait jamais (22/12/2026). */
    readonly property bool taskActive: !pill.fullscreenMon && !pill.stripBar && ArchMenu.inBubble && ArchMenu.tagShown && pill.monFocusedOrOnly
    readonly property bool xferActive: !pill.fullscreenMon && !pill.stripBar && Flags.xferIsland && Activity.count > 0 && pill.monFocusedOrOnly
    readonly property var stackIds: ["task", "xfer", "dl", "tor", "copy", "backup"].filter(function (id) { return root.isActive(id); })
    function isActive(id) {
        return id === "task" ? taskActive : id === "xfer" ? xferActive : id === "dl" ? dlActive : id === "tor" ? torActive
            : id === "copy" ? copyActive : id === "backup" ? backupActive : false;
    }
    /** Regroupement dès 2 bulles de la pile (téléchargements, torrents, copie, rappel de sauvegarde) ; avant : dès 3 bulles
     *  au total, dont au moins 2 de la pile (demande du 31/10/2026 : « quand il y a deux îles, on regroupe »).
     *  Avant : aussi dès 2 transferts « qui ne tiennent pas », critère de
     *  largeur qui variait avec les débits → la pile se formait / se défaisait
     *  en boucle. */
    readonly property bool stackWanted: stackIds.length >= 2
    property bool stacked: false
    property bool stackOpen: false
    readonly property bool stackHovered: stackBubble.capHovered
        || (stacked && stackIds.some(function (id) { return root.flowItem(id).capHovered; }))
    onStackWantedChanged: stackTimer.restart()
    onStackHoveredChanged: {
        if (stackHovered) { stackCloseTimer.stop(); if (stacked) stackOpen = true; }
        else { stackCloseTimer.restart(); if (stacked !== stackWanted) stackTimer.restart(); }
    }
    // Empiler : vite ; dépiler : après 10 s, et jamais pendant le survol
    Timer {
        id: stackTimer
        interval: root.stackWanted ? 250 : 10000
        onTriggered: if (root.stackHovered) restart(); else { root.stacked = root.stackWanted; if (!root.stacked) root.stackOpen = false; }
    }
    Timer { id: stackCloseTimer; interval: 700; onTriggered: root.stackOpen = false }
    /** Tiroir : une activité qui rejoint la pile (ou la forme) l'ouvre 2,5 s, pour la voir entrer dedans, puis la referme. */
    property var _prevStackIds: []
    onStackIdsChanged: {
        var prev = root._prevStackIds, added = stackIds.filter(function (id) { return prev.indexOf(id) < 0; });
        root._prevStackIds = stackIds;
        if (added.length > 0 && stackIds.length >= 2 && !Flags.reduceMotion) peekOpen.restart();
    }
    Timer { id: peekOpen; interval: 320; onTriggered: if (root.stacked) { root.stackOpen = true; peekClose.restart(); } }
    Timer { id: peekClose; interval: 2600; onTriggered: if (!root.stackHovered) root.stackOpen = false }
    function stackShows(id) { return isActive(id) && (!stacked || stackOpen); }
    /** Éventail : colonne sous la pile, alignée sur son bord gauche (ou droit
     *  si la pile est à gauche de l'horloge, pour rester sous elle). */
    readonly property real stackColX: stackBubble.x
    readonly property var stackDys: {
        var acc = 30 * pill.s, out = {};
        for (var i = 0; i < stackIds.length; i++) {
            var it = flowItem(stackIds[i]);
            out[stackIds[i]] = acc;
            acc += it.height + 6 * pill.s;
        }
        return out;
    }
    function stackDy(id) { return stacked && stackOpen && stackDys[id] !== undefined ? stackDys[id] : 0; }
    readonly property real stackColW: stackIds.reduce(function (a, id) { return Math.max(a, root.flowItem(id).width); }, 0)
    StackBubble {
        id: stackBubble
        keepOnHide: true
        masked: pill.xferMasked
        s: pill.s
        restH: pill.restH
        shown: root.stacked && root.stackIds.length > 0
        ids: root.stackIds
        open: root.stackOpen
        x: root.flowX("stack")
        row: root.flowRow("stack")
    }

    /**
     * ── Placement des bulles ─────────────────────────────────────────────
     * Un seul calcul pour toutes les bulles temporaires (avant : chacune se
     * calait après la précédente, sans limite → avec beaucoup de transferts
     * elles passaient sous la bulle réseau et se chevauchaient).
     * Wifi / réseau saturé restent collés à droite de l'horloge.
     * Les autres, par ordre de priorité (flowOrder) :
     *   1. à droite, tant qu'il reste de la place avant la bulle réseau ;
     *   2. sinon à gauche, après média / Jellyfin / visionnage, jusqu'au bord ;
     *   3. sinon sur un second rang, sous l'horloge (row 1).
     * Une nouvelle bulle : l'ajouter à flowOrder / flowItem, avec
     *   x: pill.flowX("id") et row: pill.flowRow("id").
     * Stabilité : un emplacement plus serré s'applique en 250 ms, un retour
     * plus large seulement après 4 s ; rien ne bouge pendant le survol d'une
     * bulle (une bulle qui se déplie ne saute pas sous la souris).
     */
    readonly property var flowOrder: ["rec", "privacy", "status", "task", "xfer", "share", "stack", "dl", "tor", "copy", "extract", "backup"]
    function flowItem(id) {
        switch (id) {
        case "rec": return pill.recBubbleItem;
        case "xfer": return xferBubble;
        case "task": return taskBubble;
        case "status": return statusBubble;
        case "privacy": return privacyBubble;
        case "stack": return stackBubble;
        case "share": return shareBubble;
        case "dl": return dlBubble;
        case "tor": return torBubble;
        case "copy": return copyBubble;
        case "extract": return extractBubble;
        case "backup": return backupBubble;
        }
        return null;
    }
    /** Transferts empilés : hors du placement (c'est la pile qui est placée). */
    function flowVisible(it) {
        if (!it || pill.fullscreenMon) return false;
        if (root.stacked && (it === dlBubble || it === torBubble || it === copyBubble || it === backupBubble
                             || it === taskBubble || it === xferBubble)) return false;
        return it.shown;
    }
    readonly property real flowGap: 12 * pill.s
    /** Bords utilisables (coordonnées du pill). */
    readonly property real flowLimitR: (netSpeedBubble.shown && !pill.stripBar) ? netSpeedBubble.x - flowGap : screenW - pill.x - 16 * pill.s
    readonly property real flowLimitL: -pill.x + 16 * pill.s
    readonly property real flowStartL: {
        var l = Math.min(leftUsed, watchBubble.shown ? watchBubble.x : 0);
        return l < 0 ? l - flowGap : -20 * pill.s - pill.stripLeftW;
    }
    /** Côté voulu de chaque bulle visible : "R", "L" ou "R2" (second rang). */
    readonly property var flowWanted: {
        var r = flowLimitR - rEndHog, l = flowStartL - flowLimitL, res = {};
        for (var i = 0; i < flowOrder.length; i++) {
            var it = flowItem(flowOrder[i]);
            if (!flowVisible(it)) continue;
            var w = it.width + flowGap;
            if (w <= r) { res[flowOrder[i]] = "R"; r -= w; }
            else if (it.width <= l) { res[flowOrder[i]] = "L"; l -= w; }
            else res[flowOrder[i]] = "R2";
        }
        return res;
    }
    /** Côté appliqué (flowWanted avec délai et gel au survol). */
    property var flowSides: ({})
    readonly property bool flowHovered: flowOrder.some(function (id) {
        var it = flowItem(id);
        return it && it.shown && it.capHovered;
    })
    function flowRank(side) { return side === "R" ? 0 : side === "L" ? 1 : 2; }
    /** Plus serré = une bulle descend de rang (R → L → R2) ou apparaît. */
    readonly property bool flowTighter: {
        for (var k in flowWanted)
            if (flowSides[k] === undefined || flowRank(flowWanted[k]) > flowRank(flowSides[k])) return true;
        return false;
    }
    function flowApply() {
        var next = {};
        if (flowHovered) {
            // Gel : on garde les côtés en place, seules les nouvelles bulles
            // reçoivent le leur.
            for (var k in flowWanted) next[k] = flowSides[k] !== undefined ? flowSides[k] : flowWanted[k];
        } else {
            next = flowWanted;
        }
        if (JSON.stringify(next) !== JSON.stringify(flowSides)) flowSides = next;
        if (flowHovered && JSON.stringify(flowWanted) !== JSON.stringify(flowSides)) flowTimer.restart();
    }
    onFlowWantedChanged: flowTimer.restart()
    onFlowHoveredChanged: if (!flowHovered) flowTimer.restart()
    Timer {
        id: flowTimer
        interval: root.flowTighter ? 250 : 4000
        onTriggered: root.flowApply()
    }
    /** Positions calculées : { id: { x, row } } ; une bulle masquée garde sa
     *  dernière position pour son fondu de sortie. */
    property var flowLast: ({})
    readonly property var flowPos: {
        var g = flowGap, rc = rEndHog, lc = flowStartL, r2 = Math.max(0, pill.width / 2 - 60 * pill.s), pos = {};
        for (var i = 0; i < flowOrder.length; i++) {
            var id = flowOrder[i], it = flowItem(id);
            if (!flowVisible(it)) continue;
            var side = flowSides[id] !== undefined ? flowSides[id] : (flowWanted[id] || "R");
            if (side === "L") { pos[id] = { x: lc - it.width, row: 0 }; lc -= it.width + g; }
            else if (side === "R2") { pos[id] = { x: r2, row: 1 }; r2 += it.width + g; }
            else { pos[id] = { x: rc + g, row: 0 }; rc += it.width + g; }
        }
        return pos;
    }
    function flowX(id) {
        var p = flowPos[id];
        if (p) { flowLast[id] = p; return p.x; }
        return flowLast[id] ? flowLast[id].x : rEndHog + flowGap;
    }
    function flowRow(id) {
        var p = flowPos[id] || flowLast[id];
        return p ? p.row : 0;
    }
    /** Étendue réelle des bulles (masque d'entrée, voir inputPad*). */
    readonly property real flowREnd: {
        var e = rEndHog;
        if (stacked && stackOpen) e = Math.max(e, stackColX + stackColW);
        for (var id in flowPos) if (flowPos[id].x >= 0) e = Math.max(e, flowPos[id].x + flowItem(id).width);
        return e;
    }
    readonly property real flowLEnd: {
        var e = 0;
        for (var id in flowPos) e = Math.min(e, flowPos[id].x);
        return e;
    }
    readonly property bool flowHasRow2: {
        for (var id in flowPos) if (flowPos[id].row === 1) return true;
        return false;
    }
    readonly property real rEndUpd: flowREnd
    /** Largeur de l'écran (le pill est centré dans une fenêtre plein écran). */
    readonly property real screenW: pill.parent ? pill.parent.width : pill.width
    /** Débit Internet ↓/↑ permanent, coin haut droit de l'écran ; point
     *  (plus de point « service hors ligne » : voir Réglages › Homelab).
     *  Hors de la chaîne, donc sa propre zone de survol dans le masque
     *  d'entrée (shell.qml, pillRegion → netSpeedItem). */
    NetSpeedBubble {
        id: netSpeedBubble
        // Toujours visible : annule le décalage du repli (masquage automatique), sauf si « Masquer avec l'île » est activé.
        // Reste à taille et place normales quand l'île se réduit en capsule (annule le zoom et le décalage), sauf si « Masquer le débit » est actif.
        transform: [
            Scale {
                origin.x: pill.width / 2 - netSpeedBubble.x
                origin.y: -netSpeedBubble.y
                xScale: Flags.netAutoHide ? 1 : 1 / Math.max(0.1, pill.hideScale)
                yScale: xScale
            },
            Translate { y: Flags.netAutoHide ? 0 : -pill.hideShift / Math.max(0.1, pill.hideScale) }
        ]
        calm: false
        forceVisible: pill.v2
        s: pill.s
        restH: pill.restH
        shown: pill.netWanted && (!pill.stripBar || pill.netAttached)
        covered: !pill.stripBar && pill.netCovered
        // Soudé à l'encoche : bord gauche droit, pas d'ondulation, même arrondi en bas à droite qu'elle.
        waveAmp: wavy && shown && !pill.netAttached ? 1.3 * s : 0
        bottomLeftRadius: pill.netAttached && !open ? 0 : radius
        bottomRightRadius: pill.netAttached && !open ? Math.min(height / 2, 19 * s) : radius
        coverStrip: pill.netCoverStrip
        // Barre : soudé au bord droit de l'encoche ; sinon dans le coin haut droit.
        x: pill.stripBar ? pill.width - 1 : Math.round(root.screenW - pill.x - 16 * pill.s - width)
    }
}
