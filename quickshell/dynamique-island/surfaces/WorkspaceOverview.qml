pragma ComponentBehavior: Bound
import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Hyprland
import Quickshell.Wayland
import "../Singletons"
import "../components"

/**
 * Vue d'ensemble des fenêtres ouvertes, groupées par bureau (+ scratchpads
 * en bas), avec une miniature live par fenêtre (ScreencopyView, capture
 * Wayland directe — aucun screenshot sur disque). Centrée comme NetTestCard
 * (même raison : contenu trop riche pour les surfaces morphant ancrées au
 * pill), défilante puisque le nombre de bureaux/fenêtres est variable.
 *
 * Note test : aucun outil de simulation de clic/glisser n'existe dans cet
 * environnement (pas de ydotool/wtype) — le glisser-déposer plus bas a été
 * relu avec soin mais jamais exercé par un vrai geste de souris.
 */
Item {
    id: root

    property real s: 1
    signal requestClose

    /** Hauteur "naturelle" du contenu (en-tête + file d'attente scrollable +
     *  marges), INDÉPENDANTE de root.height (anchors.fill plus bas) — lue
     *  par shell.qml pour donner à overviewCard exactement la hauteur dont
     *  le contenu a besoin, repliée ou pas, plutôt qu'une carte à taille
     *  fixe qui laissait un grand vide en dessous une fois les scratchpads
     *  repliés. 50/16 = mêmes marges que le header/Flickable plus bas.
     */
    readonly property real naturalHeight: 46 * root.s + col.implicitHeight + 4 * root.s
    /** Largeur « naturelle » : le plus grand bureau (ou 2 vignettes au minimum), 6 colonnes au plus ; la carte ne s'étale plus pour rien. */
    readonly property real naturalWidth: {
        var mx = 2;
        for (var i = 0; i < root.wsList.length; i++) {
            var tls = root.wsList[i].toplevels ? root.wsList[i].toplevels.values : [];
            mx = Math.max(mx, tls.length);
        }
        if (root.scratchpadsOpen) mx = Math.max(mx, root.scratchpadList.length);
        mx = Math.min(6, mx);
        return Math.max(360 * root.s, mx * (144 + 10) * root.s - 10 * root.s + 40 * root.s);
    }

    // Remplit son conteneur (le Loader, lui-même ancré sur overviewCard dans
    // shell.qml) plutôt que deux largeurs/hauteurs fixes à maintenir en
    // synchro à la main : redimensionner la carte dans shell.qml suffit
    // désormais, rien à retoucher ici.
    anchors.fill: parent

    /** Forcer un refresh à l'ouverture : juste après un (re)démarrage de
     *  Quickshell, Hyprland.workspaces/toplevels restent vides tant qu'aucun
     *  évènement n'est arrivé par ailleurs (même défaut déjà documenté pour
     *  focusedMonitor/monitors) — sans ça la vue affichait "Aucune fenêtre
     *  ouverte" alors que des fenêtres existaient bel et bien.
     */
    Component.onCompleted: {
        if (typeof Hyprland !== "undefined" && Hyprland) {
            Hyprland.refreshWorkspaces();
            Hyprland.refreshToplevels();
        }
        activeWsProc.running = true;
        hiddenProc.running = true;
    }

    /** Fenêtres masquées : le bureau que Super+D (ou le verrou) a masqué sur un écran (état de toggle_show_desktop.sh) et les
     *  scratchpads qui ne sont pas affichés à l'écran n'apparaissent pas dans l'aperçu. Instantané pris à l'ouverture. */
    property var hiddenWs: []
    property var visibleSpecials: []
    property bool hiddenReady: false
    Process {
        id: hiddenProc
        command: ["sh", "-c", "d=\"${XDG_RUNTIME_DIR:-/tmp}/hypr_showdesktop\"; hyprctl -j monitors | jq -r '.[] | \"\\(.name) \\(.activeWorkspace.id) \\(.specialWorkspace.name)\"' | while read -r n a sp; do [ \"$a\" -gt 900 ] 2>/dev/null && echo \"H $(cat \"$d/$n\" 2>/dev/null)\"; [ -n \"$sp\" ] && echo \"S ${sp#special:}\"; done; true"]
        stdout: StdioCollector {
            onStreamFinished: {
                var h = [], v = [];
                var lines = this.text.split("\n");
                for (var i = 0; i < lines.length; i++) {
                    var l = lines[i].trim();
                    if (l.indexOf("H ") === 0 && /^[0-9]+$/.test(l.slice(2))) h.push(parseInt(l.slice(2)));
                    else if (l.indexOf("S ") === 0) v.push(l.slice(2));
                }
                root.hiddenWs = h;
                root.visibleSpecials = v;
                root.hiddenReady = true;
            }
        }
    }

    /** Bureau actif : PAS HyprlandWorkspace.active/focused (Quickshell), qui
     *  restent faux après un changement de bureau tant qu'un évènement de
     *  plus n'a pas forcé un resync — [[Workspaces]] (dots du pill) contourne
     *  déjà ce même défaut en lisant hyprctl -j directement plutôt que ces
     *  modèles ; même repli ici. Snapshot pris à l'ouverture (vue ponctuelle,
     *  pas un dock permanent à tenir à jour en live).
     */
    property int activeWsId: -1
    Process {
        id: activeWsProc
        command: ["hyprctl", "-j", "activeworkspace"]
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    root.activeWsId = JSON.parse(this.text).id;
                } catch (e) { }
            }
        }
    }

    /** Seulement les bureaux normaux (id > 0) qui ont au moins une fenêtre :
     *  un bureau vide n'a rien à montrer, et la liste resterait sinon
     *  encombrée par 10 bureaux la plupart du temps inoccupés. */
    readonly property var wsList: {
        var all = (typeof Hyprland !== "undefined" && Hyprland && Hyprland.workspaces) ? Hyprland.workspaces.values : [];
        var out = [];
        for (var i = 0; i < all.length; i++) {
            var w = all[i];
            if (!w || w.id === undefined || w.id <= 0)
                continue;
            if (root.hiddenWs.indexOf(w.id) >= 0)
                continue;
            var tls = w.toplevels ? w.toplevels.values : [];
            if (tls.length === 0)
                continue;
            out.push(w);
        }
        // Tri par activité récente (voir WindowActivity) plutôt que par
        // numéro : le bureau le plus récemment visité remonte en haut, pas
        // besoin de scroller pour retrouver celui qu'on vient de quitter.
        // Jamais visité depuis le démarrage de Quickshell (rank 0) ->
        // toujours en fin de liste, pas de tri aléatoire pour ceux-là.
        out.sort(function (a, b) { return WindowActivity.wsActivityRank(b.id) - WindowActivity.wsActivityRank(a.id); });
        return out;
    }

    /** Scratchpads (special workspaces dédiés, voir scratchpad-comms.sh) qui
     *  ont actuellement une fenêtre — même liste d'apps que ce script, pour
     *  ne jamais en afficher un qui n'existe pas côté clavier. */
    readonly property var scratchpadNames: ["telegram", "signal", "zapfast", "spotify", "terminal", "protonpass", "localsend", "qbittorrent", "jellyfin"]
    readonly property var scratchpadLabels: ({
        telegram: "Telegram", signal: "Signal", zapfast: "ZapFast", spotify: "Spotify",
        terminal: "Terminal", protonpass: "Proton Pass", localsend: "LocalSend",
        qbittorrent: "qBittorrent", jellyfin: "Jellyfin"
    })
    readonly property var scratchpadList: {
        var all = (typeof Hyprland !== "undefined" && Hyprland && Hyprland.workspaces) ? Hyprland.workspaces.values : [];
        var byName = {};
        for (var i = 0; i < all.length; i++) {
            var w = all[i];
            if (w && w.name && w.name.indexOf("special:") === 0)
                byName[w.name.slice(8)] = w;
        }
        var out = [];
        for (var j = 0; j < root.scratchpadNames.length; j++) {
            var nm = root.scratchpadNames[j];
            if (!root.hiddenReady || root.visibleSpecials.indexOf(nm) < 0)
                continue;
            var w2 = byName[nm];
            var tls = (w2 && w2.toplevels) ? w2.toplevels.values : [];
            if (tls.length > 0)
                out.push({ key: nm, label: root.scratchpadLabels[nm] || nm, tl: tls[0] });
        }
        return out;
    }
    /** Repliée par défaut (voir section SCRATCHPADS plus bas) : garde la vue
     *  compacte à l'ouverture, pas besoin de l'info en permanence. */
    property bool scratchpadsOpen: false

    function focusToplevel(addr) {
        // Même forme que minimizeWindow/restoreWindow dans shell.qml : passée
        // telle quelle (pas enrobée dans un hl.dispatch(...) en plus), c'est
        // la syntaxe qui marche réellement avec Hyprland.dispatch() — l'avoir
        // enrobée une première fois ici ne faisait rien cliquer nulle part.
        // HyprlandToplevel.address ne porte PAS le préfixe "0x" (contrairement
        // à hyprctl -j) : confirmé en vrai via le log ("window not found" sur
        // une adresse sans 0x) — il faut le rajouter à la main.
        var full = addr.indexOf("0x") === 0 ? addr : "0x" + addr;
        if (typeof Hyprland !== "undefined" && Hyprland)
            Hyprland.dispatch("hl.dsp.focus({ window = 'address:" + full + "' })");
        root.requestClose();
    }

    /** Cliquer l'en-tête d'un bureau (pas forcément une vignette précise) y
     *  bascule directement — pratique pour un bureau qu'on veut juste
     *  retrouver, même sans viser une fenêtre en particulier. */
    function focusWorkspace(id) {
        if (typeof Hyprland !== "undefined" && Hyprland)
            Hyprland.dispatch("hl.dsp.focus({ workspace = " + id + " })");
        root.requestClose();
    }

    /** Même bascule que le clavier (Mod+Alt+<touche>) / scratchpad-comms.sh,
     *  rejouée en Lua direct — deux instructions comme côté bash
     *  (toggle_special() y fait pareil : "local d = ...; hl.dispatch(d)"). */
    function toggleScratchpad(name) {
        if (typeof Hyprland !== "undefined" && Hyprland)
            Hyprland.dispatch("local d = hl.dsp.workspace.toggle_special('" + name + "'); hl.dispatch(d)");
        root.requestClose();
    }

    function closeToplevel(tl) {
        if (tl && tl.wayland)
            tl.wayland.close();
    }

    // ───────────────────────── Tuilage à deux (Maj+clic) ──────────────────
    // Maj+clic sur une première vignette la retient (badge distinct, voir
    // WindowTile.isPendingLink) ; Maj+clic sur une deuxième déplace celle-ci
    // sur le bureau de la première et bascule dessus — Hyprland tuile les
    // deux automatiquement si elles sont toutes deux en mode tuilé (pas de
    // dispatch dédié "tuiler ces deux fenêtres", l'effet vient juste de les
    // réunir sur le même bureau). Resélectionner la même vignette annule.
    property var tileLinkA: null
    property int tileLinkAWsId: -1

    function pickForTiling(tl, wsId) {
        if (!tl)
            return;
        if (root.tileLinkA === tl) {
            root.tileLinkA = null;
            root.tileLinkAWsId = -1;
            return;
        }
        if (root.tileLinkA === null) {
            root.tileLinkA = tl;
            root.tileLinkAWsId = wsId;
            return;
        }
        var a = root.tileLinkA, wsIdA = root.tileLinkAWsId;
        root.tileLinkA = null;
        root.tileLinkAWsId = -1;
        if (typeof Hyprland === "undefined" || !Hyprland || wsIdA <= 0)
            return;
        var addrB = tl.address.indexOf("0x") === 0 ? tl.address : "0x" + tl.address;
        Hyprland.dispatch("hl.dsp.window.move({ workspace = " + wsIdA + ", window = 'address:" + addrB + "' })");
        root.focusWorkspace(wsIdA);
    }

    // ───────────────────────── Navigation clavier ─────────────────────────
    // Une seule liste à plat (bureaux dans l'ordre affiché, puis scratchpads)
    // plutôt qu'une grille 2D par bureau : tous les bureaux et la section
    // scratchpads partagent la même largeur (flick.width) et la même taille
    // de vignette, donc le même nombre de colonnes par ligne (colsPerRow) —
    // Haut/Bas peut donc traiter l'ensemble comme une seule grille continue
    // (±colsPerRow), quitte à traverser occasionnellement une limite de
    // section, sans rien recalculer par bureau.
    readonly property var allTiles: {
        var out = [];
        for (var i = 0; i < root.wsList.length; i++) {
            var tls = root.wsList[i].toplevels ? root.wsList[i].toplevels.values : [];
            for (var j = 0; j < tls.length; j++)
                out.push({ tl: tls[j], isScratchpad: false, scratchKey: "" });
        }
        // Repliés (scratchpadsOpen=false) : exclus de la navigation clavier,
        // sinon le curseur pourrait sélectionner une vignette invisible.
        if (root.scratchpadsOpen)
            for (var k = 0; k < root.scratchpadList.length; k++)
                out.push({ tl: root.scratchpadList[k].tl, isScratchpad: true, scratchKey: root.scratchpadList[k].key });
        return out;
    }
    readonly property int colsPerRow: Math.max(1, Math.floor((flick.width + 10 * root.s) / (144 * root.s + 10 * root.s)))
    property int selectedIndex: -1
    readonly property var selectedTl: (root.selectedIndex >= 0 && root.selectedIndex < root.allTiles.length)
        ? root.allTiles[root.selectedIndex].tl : null
    // Pas dans Component.onCompleted (déjà pris par le refresh ci-dessus,
    // et de toute façon allTiles est encore vide à ce moment précis tant
    // que Hyprland.workspaces/toplevels n'ont pas fini leur résync async,
    // voir le commentaire plus haut) : réagit à CHAQUE recalcul d'allTiles
    // jusqu'à ce qu'une vraie sélection existe, ce qui couvre nativement
    // le délai de résync sans rien dupliquer.
    onAllTilesChanged: if (root.selectedIndex < 0 && root.allTiles.length > 0) root.selectedIndex = 0

    /** Garde la vignette sélectionnée visible pendant qu'on navigue — sans
     *  ça, Haut/Bas pouvait déplacer la sélection hors de la zone visible du
     *  Flickable sans aucun repère pour l'utilisateur. */
    function ensureTileVisible(item) {
        var p = item.mapToItem(flick.contentItem, 0, 0);
        var top = p.y, bottom = p.y + item.height;
        if (top < flick.contentY)
            flick.contentY = Math.max(0, top - 10 * root.s);
        else if (bottom > flick.contentY + flick.height)
            flick.contentY = Math.min(Math.max(0, flick.contentHeight - flick.height), bottom - flick.height + 10 * root.s);
    }

    function activateSelected() {
        if (root.selectedIndex < 0 || root.selectedIndex >= root.allTiles.length)
            return;
        var t = root.allTiles[root.selectedIndex];
        if (t.isScratchpad)
            root.toggleScratchpad(t.scratchKey);
        else
            root.focusToplevel(t.tl.address);
    }

    function closeSelectedTile() {
        if (root.selectedIndex >= 0 && root.selectedIndex < root.allTiles.length)
            root.closeToplevel(root.allTiles[root.selectedIndex].tl);
    }

    /** moveSelection(dx, dy) : dx=±1 pour Gauche/Droite, dy=±1 pour Haut/Bas
     *  (±colsPerRow en interne). Appelé depuis shell.qml — PAS de
     *  Keys.onPressed ici : focusScope.forceActiveFocus() (shell.qml) ne
     *  fait gagner l'activeFocus qu'à focusScope lui-même, jamais à cet item
     *  chargé dynamiquement par le Loader, même avec `focus: true` posé ici
     *  (vérifié empiriquement : activeFocus reste faux après ouverture,
     *  Keys.onPressed ici ne se déclenche jamais). focusScope porte déjà son
     *  propre Keys.onPressed, qui gère pareillement 1-9 pour cette même vue
     *  — mêmes raisons, même mécanisme, juste étendu aux flèches/Entrée/Suppr
     *  en appelant ces fonctions sur overviewLoader.item. */
    function moveSelection(dx, dy) {
        var n = root.allTiles.length;
        if (n === 0)
            return;
        if (root.selectedIndex < 0) {
            root.selectedIndex = 0;
            return;
        }
        if (dx !== 0)
            root.selectedIndex = Math.max(0, Math.min(n - 1, root.selectedIndex + dx));
        if (dy !== 0)
            root.selectedIndex = Math.max(0, Math.min(n - 1, root.selectedIndex + dy * root.colsPerRow));
    }

    // ───────────────────────── Glisser-déposer entre bureaux ─────────────
    // drag.target natif de MouseArea (pas de calcul de seuil/delta à la
    // main) sur un ghost léger hors Flow/Column (dragGhost, root-level) :
    // Qt gère lui-même le suivi du curseur et la distinction clic/glisser
    // (drag.threshold), bien plus fiable qu'un recalcul manuel — surtout
    // vu qu'aucun outil ne permet de simuler un vrai glisser ici pour
    // vérifier une version maison. La vignette d'origine ne bouge pas :
    // seul l'id du bureau visé change de surbrillance pendant le glisser.
    property bool dragActive: false
    property string dragLabel: ""
    property int dropTargetWsId: -1
    property var wsHeaderItems: ({})

    function wsIdAtPoint(x, y) {
        var keys = Object.keys(root.wsHeaderItems);
        for (var i = 0; i < keys.length; i++) {
            var item = root.wsHeaderItems[keys[i]];
            if (!item)
                continue;
            var p = item.mapToItem(root, 0, 0);
            if (x >= p.x && x <= p.x + item.width && y >= p.y && y <= p.y + item.height)
                return parseInt(keys[i]);
        }
        return -1;
    }

    // ───────────────────────── Aperçu agrandi au survol ───────────────────
    property var previewTl: null
    property var previewSourceItem: null

    Item {
        anchors.top: parent.top
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.margins: 18 * root.s
        height: 20 * root.s

        Row {
            anchors.left: parent.left
            anchors.verticalCenter: parent.verticalCenter
            spacing: 8 * root.s

            Text {
                anchors.verticalCenter: parent.verticalCenter
                text: "VUE D'ENSEMBLE"
                color: Ui.liquid ? Ui.label2 : Theme.subtle
                font.family: Theme.font
                font.pixelSize: 10 * root.s
                font.weight: Font.DemiBold
                font.capitalization: Font.AllUppercase
                font.letterSpacing: 1.4 * root.s
            }
            Text {
                anchors.verticalCenter: parent.verticalCenter
                text: "· " + root.wsList.length + (root.wsList.length > 1 ? " bureaux" : " bureau") + " · " + (function () {
                    var n = 0;
                    for (var i = 0; i < root.wsList.length; i++) n += root.wsList[i].toplevels ? root.wsList[i].toplevels.values.length : 0;
                    return n + (n > 1 ? " fenêtres" : " fenêtre");
                })()
                color: Theme.faint
                font.family: Theme.font
                font.pixelSize: 10 * root.s
            }
        }

    }

    Text {
        anchors.centerIn: parent
        visible: root.wsList.length === 0 && root.scratchpadList.length === 0
        text: "Aucune fenêtre ouverte"
        color: Theme.faint
        font.family: Theme.font
        font.pixelSize: 12 * root.s
    }

    Flickable {
        id: flick
        anchors.top: parent.top
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.bottom: parent.bottom
        anchors.topMargin: 50 * root.s
        anchors.leftMargin: 18 * root.s
        anchors.rightMargin: 18 * root.s
        anchors.bottomMargin: 16 * root.s
        contentWidth: width
        contentHeight: col.implicitHeight
        clip: true
        boundsBehavior: Flickable.StopAtBounds

        Column {
            id: col
            width: flick.width
            spacing: 14 * root.s

            Repeater {
                model: root.wsList

                Item {
                    id: wsItem
                    required property var modelData
                    readonly property var ws: wsItem.modelData
                    readonly property bool isActive: wsItem.ws.id === root.activeWsId
                    width: col.width
                    height: wsCol.implicitHeight + 18 * root.s

                    Component.onCompleted: root.wsHeaderItems[wsItem.ws.id] = wsItem
                    Component.onDestruction: if (root.wsHeaderItems[wsItem.ws.id] === wsItem) delete root.wsHeaderItems[wsItem.ws.id]

                    Rectangle {
                        anchors.fill: parent
                        radius: Ui.shape(14) * root.s
                        color: Qt.alpha(Theme.cream, wsItem.isActive ? 0.055 : 0.028)
                        border.width: 1
                        border.color: wsItem.isActive ? Qt.alpha(Theme.vermLit, 0.38) : Qt.alpha(Theme.cream, 0.07)
                        Behavior on color { ColorAnimation { duration: Motion.fast } }
                    }

                    /** Cible de dépôt pendant un glisser — seul cas qui mérite
                     *  un repère de fond : le bureau actif se lit déjà au
                     *  point/texte en gras ci-dessous, pas besoin d'un bandeau
                     *  en plus (voir [[Workspaces]], mêmes dots du pill, sans
                     *  fond coloré). Lavis discret plutôt qu'un aplat plein. */
                    Rectangle {
                        anchors.fill: parent
                        visible: root.dropTargetWsId === wsItem.ws.id
                        radius: Ui.shape(14) * root.s
                        color: Qt.alpha(Theme.vermLit, 0.08)
                        border.width: 1
                        border.color: Qt.alpha(Theme.vermLit, 0.4)
                    }

                    Column {
                        id: wsCol
                        anchors.fill: parent
                        anchors.margins: 9 * root.s
                        spacing: 8 * root.s

                        Item {
                            width: parent.width
                            height: wsHeaderRow.implicitHeight

                            Row {
                                id: wsHeaderRow
                                spacing: 8 * root.s

                                Rectangle {
                                    anchors.verticalCenter: parent.verticalCenter
                                    width: 7 * root.s
                                    height: 7 * root.s
                                    radius: width / 2
                                    color: wsItem.isActive ? Theme.vermLit : Theme.faint
                                }
                                // Le compte de fenêtres ("· N fenêtre(s)") a
                                // été retiré : déjà visible d'un coup d'oeil
                                // en comptant les vignettes juste en dessous,
                                // pur doublon textuel.
                                Text {
                                    text: "Bureau " + wsItem.ws.id + (wsItem.ws.name && wsItem.ws.name !== String(wsItem.ws.id) ? " · " + wsItem.ws.name : "")
                                    color: (wsHeaderArea.containsMouse || wsItem.isActive) ? Theme.cream : Theme.subtle
                                    font.family: Theme.font
                                    font.weight: Font.DemiBold
                                    font.pixelSize: 11.5 * root.s
                                }
                            }

                            MouseArea {
                                id: wsHeaderArea
                                anchors.fill: wsHeaderRow
                                anchors.margins: -4 * root.s
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: root.focusWorkspace(wsItem.ws.id)
                            }
                        }

                        Flow {
                            width: parent.width
                            spacing: 10 * root.s

                            Repeater {
                                model: wsItem.ws.toplevels ? wsItem.ws.toplevels.values : []

                                WindowTile { s: root.s; wsId: wsItem.ws.id }
                            }
                        }
                    }
                }
            }

            /** Scratchpads : section séparée, même gabarit de vignette que les
             *  bureaux normaux mais pas de regroupement par bureau (chacun vit
             *  dans son propre special workspace) — clic = toggle (montrer/
             *  cacher), pas un focus de bureau classique. */
            Column {
                width: col.width
                spacing: 8 * root.s
                visible: root.scratchpadList.length > 0

                Rectangle { width: parent.width; height: 1; color: Ui.flat ? "transparent" : Theme.hair }

                /** Repliée par défaut (même convention que l'historique
                 *  Jellyfin) : le compte reste visible dans l'en-tête même
                 *  replié, pas besoin de déplier pour savoir s'il y a
                 *  quelque chose dedans. */
                Item {
                    width: parent.width
                    height: scratchHeaderRow.implicitHeight + 4 * root.s

                    Row {
                        id: scratchHeaderRow
                        spacing: 8 * root.s
                        topPadding: 4 * root.s

                        GlyphIcon {
                            anchors.verticalCenter: parent.verticalCenter
                            width: 10 * root.s
                            height: 10 * root.s
                            name: root.scratchpadsOpen ? "chevron-down" : "chevron-right"
                            color: Theme.faint
                            stroke: 1.9
                        }
                        GlyphIcon {
                            anchors.verticalCenter: parent.verticalCenter
                            width: 13 * root.s
                            height: 13 * root.s
                            name: "layers"
                            color: Ui.faintText
                            stroke: 1.8
                        }
                        Text {
                            anchors.verticalCenter: parent.verticalCenter
                            text: "SCRATCHPADS · " + root.scratchpadList.length
                            color: Ui.faintText
                            font.family: Theme.font
                            font.pixelSize: 10 * root.s
                            font.weight: Font.Medium
                            font.capitalization: Font.AllUppercase
                            font.letterSpacing: 0.8 * root.s
                        }
                    }

                    MouseArea {
                        anchors.fill: scratchHeaderRow
                        anchors.margins: -4 * root.s
                        cursorShape: Qt.PointingHandCursor
                        onClicked: root.scratchpadsOpen = !root.scratchpadsOpen
                    }
                }

                Flow {
                    width: parent.width
                    spacing: 10 * root.s
                    // Pas de `visible: false` : ça couperait net l'animation
                    // de hauteur avant qu'elle ait pu jouer. clip + hauteur
                    // à 0 suffit à cacher le contenu une fois repliée.
                    height: root.scratchpadsOpen ? implicitHeight : 0
                    clip: true
                    Behavior on height { NumberAnimation { duration: Motion.fast; easing.type: Motion.easeStandard } }

                    Repeater {
                        model: root.scratchpadList

                        WindowTile {
                            s: root.s
                            isScratchpad: true
                        }
                    }
                }
            }
        }
    }

    /** Repère "il y a plus en dessous" : hors du Flickable (sinon il défile
     *  avec le contenu au lieu de rester collé en bas de la carte) —
     *  s'efface tout seul une fois arrivé en bas, plutôt qu'un fondu
     *  permanent qui laisserait croire qu'il reste toujours du contenu
     *  caché. */
    Rectangle {
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.bottom: parent.bottom
        height: 36 * root.s
        visible: flick.contentHeight > flick.height + 2
            && flick.contentY < flick.contentHeight - flick.height - 2
        gradient: Gradient {
            GradientStop { position: 0.0; color: "transparent" }
            GradientStop { position: 1.0; color: Ui.fillBot }
        }
    }

    /** Vignette réutilisée pour les bureaux normaux ET les scratchpads :
     *  modelData est soit un HyprlandToplevel direct (bureaux), soit un
     *  {key,label,tl} (scratchpads) — tl résout vers le même type dans les
     *  deux cas, isScratchpad ne change que le clic et le petit badge cadenas. */
    component WindowTile: Rectangle {
        id: tile
        required property var modelData
        property real s: 1
        property bool isScratchpad: false
        // Bureau d'appartenance (voir root.pickForTiling) : connu seulement
        // pour les vignettes de bureau normal, instancié explicitement au
        // Repeater plus bas — -1 pour les scratchpads (vivent dans leur
        // propre bureau spécial, le tuilage Maj+clic ne leur est pas proposé).
        property int wsId: -1
        readonly property var tl: tile.isScratchpad ? tile.modelData.tl : tile.modelData
        readonly property string scratchKey: tile.isScratchpad ? tile.modelData.key : ""
        readonly property string appClass: tile.tl.lastIpcObject ? (tile.tl.lastIpcObject.class || "") : ""
        readonly property string label: tile.isScratchpad ? tile.modelData.label : (tile.tl.title.length > 0 ? tile.tl.title : tile.appClass)
        // Curseur clavier (voir root.allTiles/selectedTl) : comparaison par
        // identité d'objet, pas par index — évite de recalculer un offset
        // par section (bureau vs scratchpads) pour chaque vignette.
        readonly property bool isSelected: root.selectedTl !== null && root.selectedTl === tile.tl
        onIsSelectedChanged: if (tile.isSelected) root.ensureTileVisible(tile)
        // Maj+clic en attente d'une deuxième vignette (voir root.pickForTiling).
        readonly property bool isPendingLink: !tile.isScratchpad && root.tileLinkA === tile.tl

        width: 144 * tile.s
        height: 94 * tile.s
        radius: 12 * tile.s
        scale: tileArea.containsMouse ? 1.02 : 1
        color: Theme.tileBg
        // Discret par défaut (Theme.border, comme toute autre carte) : le
        // survol éclaircit juste vers le neutre (même convention que les
        // lignes de réglages — Theme.cream, pas l'accent), l'accent n'est
        // réservé qu'à la fenêtre réellement active (état, pas interaction).
        // Le curseur clavier (isSelected) passe devant les deux : c'est ce
        // que Entrée/Suppr vont réellement affecter, ça doit se voir en
        // priorité sur tout le reste. isPendingLink (Maj+clic en attente)
        // passe devant tout le reste : état temporaire rare, doit sauter
        // aux yeux pour ne pas oublier quelle vignette est en attente.
        border.width: tile.isPendingLink || tile.isSelected ? 2 : (tile.tl.activated ? 1.5 : 1)
        border.color: tile.isPendingLink ? Theme.onGlow
            : tile.isSelected ? Theme.cream
            : (tile.tl.activated ? Qt.alpha(Theme.vermLit, 0.55) : (tileArea.containsMouse ? Qt.alpha(Theme.cream, 0.3) : Theme.border))
        clip: true

        Behavior on scale { NumberAnimation { duration: Motion.fast; easing.type: Motion.easeStandard } }
        Behavior on border.color { ColorAnimation { duration: Motion.fast } }

        ScreencopyView {
            id: shot
            anchors.fill: parent
            captureSource: tile.tl.wayland
            live: true
        }

        /** Pas (encore) d'image — surface suspendue, bureau non rendu, ou
         *  appli qui ne partage pas son contenu : un repère lisible plutôt
         *  qu'un pavé noir qui a l'air cassé. */
        Column {
            anchors.centerIn: parent
            visible: !shot.hasContent
            spacing: 5 * tile.s

            GlyphIcon {
                anchors.horizontalCenter: parent.horizontalCenter
                width: 17 * tile.s
                height: 17 * tile.s
                name: tile.isScratchpad ? "layers" : "app-window"
                color: Theme.faint
                stroke: 1.6
            }
            Text {
                anchors.horizontalCenter: parent.horizontalCenter
                width: tile.width - 16 * tile.s
                horizontalAlignment: Text.AlignHCenter
                elide: Text.ElideRight
                text: tile.appClass
                color: Theme.faint
                font.family: Theme.font
                font.pixelSize: 10 * tile.s
            }
        }

        /** Icône d'appli en médaillon : repère instantané au survol rapide,
         *  surtout utile tant que la capture live n'a pas encore de frame.
         *  Silencieux si l'icône theme ne connaît pas cette classe. */
        Rectangle {
            visible: appIcon.status === Image.Ready
            anchors.left: parent.left
            anchors.top: parent.top
            anchors.margins: 4 * tile.s
            width: 22 * tile.s
            height: 22 * tile.s
            radius: width / 2
            color: Qt.alpha(Ui.fillBot, 0.92)
            border.width: 1
            border.color: Qt.alpha(Theme.cream, 0.12)

            Image {
                id: appIcon
                anchors.centerIn: parent
                width: 15 * tile.s
                height: 15 * tile.s
                fillMode: Image.PreserveAspectFit
                smooth: true
                // Icône de l'entrée .desktop de la classe (ex. jellyfin-desktop), sinon le nom de la classe ; vide si le thème ne la connaît pas
                // (l'ancien appel renvoyait l'icône « manquante » magenta).
                source: Quickshell.iconPath((DesktopEntries.heuristicLookup(tile.appClass) || { icon: tile.appClass.toLowerCase() }).icon || "", true)
            }
        }

        /** Ménage visuel : repère discret sur les fenêtres pas refocalisées
         *  depuis un moment (voir WindowActivity) — seuil à 30 min pour
         *  éviter le bruit sur tout ce qu'on vient de quitter il y a deux
         *  minutes. Jamais sur les scratchpads (sémantique différente,
         *  montrer/cacher plutôt que focus) ; cède sa place à closeBadge
         *  au survol plutôt que de se superposer. */
        Text {
            id: inactiveBadge
            readonly property int mins: tile.isScratchpad ? -1 : WindowActivity.minutesSince(tile.tl.address)
            visible: !tileArea.containsMouse && !closeTileArea.containsMouse && mins >= 30
            anchors.right: parent.right
            anchors.top: parent.top
            anchors.margins: 6 * tile.s
            text: mins >= 60 ? Math.floor(mins / 60) + "h" : mins + "min"
            color: Theme.faint
            font.family: Theme.font
            font.pixelSize: 10 * tile.s
            font.weight: Font.DemiBold
            font.features: { "tnum": 1 }
        }

        /** Fermeture directe, sans aller sur la fenêtre — visible seulement
         *  au survol pour ne pas polluer la vignette au repos. Une MouseArea
         *  dédiée, déclarée après tileArea : sur leur petite zone commune,
         *  c'est elle qui reçoit le clic en premier (pas de double action). */
        Rectangle {
            id: closeBadge
            visible: tileArea.containsMouse || closeTileArea.containsMouse
            anchors.right: parent.right
            anchors.top: parent.top
            anchors.margins: 4 * tile.s
            width: 15 * tile.s
            height: 15 * tile.s
            radius: width / 2
            // Lavis d'accent au survol (même recette que les icônes de
            // sambaAlert/battAlert : Qt.alpha(vermLit, ~0.2), jamais un
            // aplat plein) plutôt qu'un bouton rouge plein qui détonnerait.
            color: closeTileArea.containsMouse ? Qt.alpha(Theme.vermLit, 0.22) : Ui.fillBot

            GlyphIcon {
                anchors.fill: parent
                anchors.margins: 3 * tile.s
                name: "close"
                color: closeTileArea.containsMouse ? Theme.vermLit : Theme.faint
                stroke: 2
            }
            MouseArea {
                id: closeTileArea
                anchors.fill: parent
                anchors.margins: -3 * tile.s
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: root.closeToplevel(tile.tl)
            }
        }

        Rectangle {
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.bottom: parent.bottom
            height: 21 * tile.s
            gradient: Gradient {
                GradientStop { position: 0.0; color: "transparent" }
                GradientStop { position: 1.0; color: Ui.fillBot }
            }

            Row {
                anchors.fill: parent
                anchors.leftMargin: 6 * tile.s
                anchors.rightMargin: 6 * tile.s
                spacing: 4 * tile.s

                GlyphIcon {
                    visible: tile.isScratchpad
                    anchors.verticalCenter: parent.verticalCenter
                    width: 8 * tile.s
                    height: 8 * tile.s
                    name: "lock"
                    color: Theme.faint
                    stroke: 2
                }
                Text {
                    anchors.verticalCenter: parent.verticalCenter
                    width: parent.width - (tile.isScratchpad ? 12 * tile.s : 0)
                    elide: Text.ElideRight
                    text: tile.label
                    color: Theme.cream
                    font.family: Theme.font
                    font.pixelSize: 10 * tile.s
                    font.weight: Font.Medium
                }
            }
        }

        Timer {
            id: previewTimer
            interval: 450
            onTriggered: {
                root.previewTl = tile.tl;
                root.previewSourceItem = tile;
            }
        }

        MouseArea {
            id: tileArea
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            // dragGhost vit au niveau racine (jamais dans un Flow/Column) :
            // drag.target peut donc lui assigner x/y directement sans
            // qu'un re-layout vienne les écraser. drag.threshold fait la
            // distinction clic/glisser nativement, pas de calcul maison.
            drag.target: tile.isScratchpad ? null : dragGhost
            drag.axis: Drag.XAndYAxis
            drag.threshold: 12 * tile.s

            onEntered: {
                previewTimer.restart();
                // Garde le curseur clavier synchro avec la souris : passer
                // de l'un à l'autre reprend là où on s'était arrêté, plutôt
                // que de sauter sur un ancien index oublié.
                for (var i = 0; i < root.allTiles.length; i++) {
                    if (root.allTiles[i].tl === tile.tl) { root.selectedIndex = i; break; }
                }
            }
            onExited: {
                previewTimer.stop();
                if (root.previewTl === tile.tl) {
                    root.previewTl = null;
                    root.previewSourceItem = null;
                }
            }

            onPressed: (mouse) => {
                var gp = tileArea.mapToItem(root, tile.width / 2, tile.height / 2);
                dragGhost.x = gp.x - dragGhost.width / 2;
                dragGhost.y = gp.y - dragGhost.height / 2;
            }
            onPositionChanged: () => {
                if (!tileArea.drag.active)
                    return;
                if (!root.dragActive) {
                    root.dragActive = true;
                    root.dragLabel = tile.label;
                    previewTimer.stop();
                    root.previewTl = null;
                    root.previewSourceItem = null;
                }
                var c = Qt.point(dragGhost.x + dragGhost.width / 2, dragGhost.y + dragGhost.height / 2);
                root.dropTargetWsId = root.wsIdAtPoint(c.x, c.y);
            }
            onReleased: (mouse) => {
                if (root.dragActive) {
                    var c = Qt.point(dragGhost.x + dragGhost.width / 2, dragGhost.y + dragGhost.height / 2);
                    var target = root.wsIdAtPoint(c.x, c.y);
                    if (target > 0 && typeof Hyprland !== "undefined" && Hyprland) {
                        var full = tile.tl.address.indexOf("0x") === 0 ? tile.tl.address : "0x" + tile.tl.address;
                        Hyprland.dispatch("hl.dsp.window.move({ workspace = " + target + ", window = 'address:" + full + "' })");
                    }
                    root.dragActive = false;
                    root.dropTargetWsId = -1;
                } else if (!tile.isScratchpad && (mouse.modifiers & Qt.ShiftModifier)) {
                    // Maj+clic : choisir/tuiler plutôt que focus direct (voir
                    // root.pickForTiling). Pas sur les scratchpads : vivent
                    // dans leur propre bureau spécial, pas de bureau cible
                    // sensé où les réunir.
                    root.pickForTiling(tile.tl, tile.wsId);
                } else if (tile.isScratchpad) {
                    root.toggleScratchpad(tile.scratchKey);
                } else {
                    root.focusToplevel(tile.tl.address);
                }
            }
        }
    }

    /** Ghost de glisser : calque libre, jamais géré par un Flow/Column, donc
     *  aucun conflit de positionnement avec le layout pendant le drag —
     *  position prise en charge par drag.target (tileArea ci-dessus), pas
     *  par un binding ici (qui se ferait justement écraser). */
    Rectangle {
        id: dragGhost
        visible: root.dragActive
        width: 160 * root.s
        height: 44 * root.s
        radius: 12 * root.s
        color: Qt.alpha(Theme.vermLit, 0.9)
        border.width: 1
        border.color: Theme.bright
        opacity: 0.95
        z: 999

        Text {
            anchors.centerIn: parent
            width: parent.width - 16 * root.s
            horizontalAlignment: Text.AlignHCenter
            elide: Text.ElideRight
            text: root.dragLabel
            color: Theme.bright
            font.family: Theme.font
            font.pixelSize: 10.5 * root.s
            font.weight: Font.DemiBold
        }
    }

    /** Aperçu agrandi : apparaît après un survol soutenu (450ms), centré sur
     *  la vignette source et bordé à l'écran. */
    Rectangle {
        id: previewCard
        visible: root.previewTl !== null
        width: 400 * root.s
        height: 260 * root.s
        radius: Ui.shape(16) * root.s
        color: Theme.cardTop
        border.width: 1.5
        border.color: Ui.edge
        GlassHighlight {}
        clip: true
        z: 998

        readonly property point anchorCenter: root.previewSourceItem
            ? root.previewSourceItem.mapToItem(root, root.previewSourceItem.width / 2, root.previewSourceItem.height / 2)
            : Qt.point(root.width / 2, root.height / 2)
        x: Math.max(10 * root.s, Math.min(root.width - width - 10 * root.s, anchorCenter.x - width / 2))
        y: Math.max(56 * root.s, Math.min(root.height - height - 10 * root.s, anchorCenter.y - height / 2))

        ScreencopyView {
            anchors.fill: parent
            anchors.margins: 2
            captureSource: root.previewTl ? root.previewTl.wayland : null
            live: root.previewTl !== null
        }

        Rectangle {
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.bottom: parent.bottom
            height: 32 * root.s
            color: Ui.fillBot

            Text {
                anchors.fill: parent
                anchors.leftMargin: 10 * root.s
                anchors.rightMargin: 10 * root.s
                verticalAlignment: Text.AlignVCenter
                elide: Text.ElideRight
                text: root.previewTl ? (root.previewTl.title.length > 0 ? root.previewTl.title : (root.previewTl.lastIpcObject ? (root.previewTl.lastIpcObject.class || "") : "")) : ""
                color: Theme.cream
                font.family: Theme.font
                font.pixelSize: 11 * root.s
            }
        }
    }
}
