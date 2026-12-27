pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Io
import "../Singletons"

/**
 * Fenêtre « Mises à jour en direct » (centrée, ouverte depuis l'île) : l'avancement et le journal en temps réel d'une mise à jour.
 *  - onglet « PC » : les étapes (MAJ · pacman, AUR · yay, Flatpak, Nettoyage), la ligne en cours et le journal de island-update.sh ;
 *  - onglet « Serveurs » : l'avancement de la mise à jour du homelab (Arr, Kuma…) et le journal de update-homelab.sh.
 * Chaque étape ou serveur montre sa durée, l'avancement et le temps restant estimé (UpdateEta) ; un clic dessus ne montre que sa partie du journal ; « Tout le journal » montre tout. Le journal se met à jour
 * tout seul et reste calé en bas tant qu'on ne remonte pas (bouton « Bas » pour y revenir). Le journal du homelab est mis en forme (✓/✗ par serveur,
 * bilan) au lieu des lignes brutes du script ; erreurs en rouge, avertissements en orange. Inactif, la fenêtre propose Vérifier / Mettre à jour. Échap ferme.
 */
Rectangle {
    id: win

    property real s: 1
    signal closeRequested()

    readonly property bool pc: Updates.liveTab !== "homelab"
    readonly property real pad: (Ui.material ? 24 : 18) * s

    gradient: Gradient {
        GradientStop { position: 0.0; color: Ui.winTop }
        GradientStop { position: 1.0; color: Ui.winBot }
    }

    focus: true
    Keys.onEscapePressed: win.closeRequested()

    // ── Journal : fichier surveillé, nettoyé (couleurs du terminal, retours chariot), filtré, 200 dernières lignes ──
    FileView {
        id: logFile
        path: win.pc ? Updates.logFile : Homelab.logFile
        watchChanges: true
        onFileChanged: reloadDebounce.restart()
        printErrors: false
    }
    // Rafale de lignes (apt, pacman) : une seule relecture et un seul rendu toutes les 250 ms.
    Timer { id: reloadDebounce; interval: 250; onTriggered: logFile.reload() }
    readonly property string rawLog: { void logFile.path; return (logFile.text() || "").replace(/\x1b\[[0-9;?]*[A-Za-z]/g, "").replace(/\r/g, "\n"); }

    /** « 1 paquet », « 3 paquets » (au lieu de « paquet(s) »). */
    function pl(n, w) { n = +n || 0; return n + " " + w + (n > 1 ? "s" : ""); }
    /** Codes d'échec des scripts, en clair. */
    readonly property var whyFr: ({ TIMEOUT: "délai dépassé", UPGRADE_FAILED: "échec d'apt", SANTE_KO: "santé KO", ERREUR: "erreur",
        SAUVEGARDE_EN_COURS: "sauvegarde vzdump en cours", SUPPRESSIONS_PREVUES: "suppressions prévues" })
    /** Ligne brute du script homelab (« DONE|Arr|ok|11|… ») en phrase ; null = ligne technique à cacher (« SRV|… »). */
    function humanHl(l) {
        if (l.indexOf("SRV|") === 0 || l === "LOCKED") return l === "LOCKED" ? "✗ Clé SSH verrouillée : aucun serveur utilisable" : null;
        var p = l.split("|");
        if (p[0] === "NOTE") return "    " + p[1] + " · " + p.slice(2).join(" · ");
        if (p[0] === "DONE") {
            var ok = p[2] === "ok", res = p[4] || "";
            return (ok ? "✓ " : "✗ ") + p[1] + " — " + win.pl(p[3], "paquet")
                + (res === "REBOOT_REQUIRED" ? ", redémarrage requis" : !ok ? " · " + (win.whyFr[res] || res || "échec") : "") + (p[5] ? " · " + p[5] : "");
        }
        if (p[0] === "SUMMARY") {
            if (p[1] === "run") return "━━ Bilan : " + win.pl(p[2], "serveur") + " mis à jour · " + win.pl(p[3], "paquet")
                + (+p[4] > 0 ? " · " + win.pl(p[4], "injoignable") : "") + (+p[5] > 0 ? " · " + p[5] + " en échec" : "");
            return null;
        }
        if (p[0] === "CLEAN") return (p[1] === "ok" ? "✓ Nettoyage : " : "✗ Nettoyage : ") + p.slice(2).join(" ");
        return l;
    }
    function esc(t) { return t.replace(/&/g, "&amp;").replace(/</g, "&lt;").replace(/>/g, "&gt;").replace(/ {2}/g, "&nbsp;&nbsp;"); }
    /** Journal en HTML : erreurs en rouge, avertissements en orange, réussites en vert, titres d'étape en accent. */
    function colored(text) {
        var bad = String(Theme.stateBad), mid = String(Theme.stateMid), good = String(Theme.stateGood), acc = String(Ui.accent);
        return text.split("\n").map(function (l) {
            var e = win.esc(l);
            if (/^━━|^\(\d+\/\d+\)/.test(l)) return "<b><font color=\"" + acc + "\">" + e + "</font></b>";
            if (/^✓/.test(l)) return "<font color=\"" + good + "\">" + e + "</font>";
            if (/^✗|échec|erreur|error|failed|fatal|injoignable|impossible/i.test(l)) return "<font color=\"" + bad + "\">" + e + "</font>";
            if (/^⚠|warn|avertissement|conflit|\.pacnew/i.test(l)) return "<font color=\"" + mid + "\">" + e + "</font>";
            return e;
        }).join("<br>");
    }

    function shown() {
        var lines = win.rawLog.split("\n");
        var f = Updates.liveFilter;
        if (f.length > 0) {
            if (win.pc) {
                // La section d'une étape va de « ━━ nom ━━ » au « ━━ » suivant.
                var out = [], on = false;
                for (var i = 0; i < lines.length; i++) {
                    var l = lines[i];
                    if (l.indexOf("━━") >= 0) on = l.indexOf("━━ " + f) >= 0;
                    if (on) out.push(l);
                }
                lines = out;
            } else {
                lines = lines.filter(function (l) { return l.toLowerCase().indexOf(f.toLowerCase()) >= 0; });
            }
        }
        if (!win.pc) lines = lines.map(win.humanHl).filter(function (l) { return l !== null; });
        if (lines.length > 200) lines = lines.slice(lines.length - 200);
        return lines.join("\n").trim();
    }
    readonly property string logText: { void win.rawLog; void Updates.liveFilter; void win.pc; return win.shown(); }

    readonly property bool active: win.pc ? Updates.running : Homelab.running
    readonly property string pLine: win.pc ? (Updates.running ? Updates.line : Updates.summary) : Homelab.line

    component Chip: Rectangle {
        id: chip
        property string label: ""
        property string hint: ""
        property bool on: false
        property color dot: "transparent"
        signal clicked()
        height: 26 * win.s
        opacity: enabled ? 1 : 0.45
        width: chipRow.implicitWidth + 20 * win.s
        radius: height / 2
        color: on ? Qt.alpha(Ui.accent, 0.18) : (area.containsMouse ? Ui.tonalHover : Ui.tonal)
        border.width: on ? 1.5 : 1
        border.color: on ? Ui.accent : Ui.cardRim
        Row {
            id: chipRow
            anchors.centerIn: parent
            spacing: 6 * win.s
            Rectangle {
                visible: chip.dot.a > 0
                anchors.verticalCenter: parent.verticalCenter
                width: 7 * win.s; height: width; radius: width / 2
                color: chip.dot
            }
            Text {
                anchors.verticalCenter: parent.verticalCenter
                text: chip.label
                color: chip.on ? Ui.accent : Theme.cream
                font.family: Theme.fontUi
                font.pixelSize: 11 * win.s
                font.weight: chip.on ? Font.Bold : Font.Medium
            }
        }
        MouseArea {
            id: area
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: chip.clicked()
        }
        Tooltip { s: win.s; placement: "below"; title: chip.hint; show: area.containsMouse && chip.hint.length > 0 }
    }

    function dotOf(state) {
        return state === "running" ? Theme.vermLit : state === "done" ? Theme.stateGood
            : state === "warn" ? Theme.stateMid : state === "failed" ? Theme.stateBad : Qt.alpha(Theme.faint, 0.6);
    }
    readonly property var pcSubs: ({ "Système": "pacman", "AUR": "yay", "Flatpak": "flatpak", "Nettoyage": "clean" })

    // ── En-tête
    Item {
        id: header
        x: win.pad
        y: win.pad
        width: win.width - 2 * win.pad
        height: 46 * win.s
        AppTitle {
            anchors.verticalCenter: parent.verticalCenter
            s: win.s
            icon: "refresh"
            title: "Mises à jour en direct"
            subtitle: win.active ? (win.pc ? Updates.stepLabel : "Homelab") + (win.pLine.length ? " · " + win.pLine : "")
                : (win.pLine.length ? win.pLine : "Aucune mise à jour en cours")
            maxW: header.width - (win.active ? 100 : 330) * win.s
        }
        Chip {
            id: closeChip
            anchors.right: parent.right
            anchors.verticalCenter: parent.verticalCenter
            label: "Fermer"
            onClicked: win.closeRequested()
        }
        // Rien ne tourne : la fenêtre n'est plus une impasse, on peut chercher et lancer d'ici.
        Row {
            visible: !win.active
            anchors.right: closeChip.left
            anchors.rightMargin: 8 * win.s
            anchors.verticalCenter: parent.verticalCenter
            spacing: 8 * win.s
            Chip {
                label: "Vérifier"
                hint: "Vérifie toutes les mises à jour disponibles"
                enabled: win.pc ? !Updates.busy : !Homelab.busy
                onClicked: { if (win.pc) Updates.check(); else Homelab.check(); }
            }
            Chip {
                readonly property int n: win.pc ? Updates.count : Homelab.toUpdate
                label: win.pc ? (n > 0 ? "Mettre à jour · " + n : "À jour")
                    : Homelab.locked ? "Clé SSH verrouillée" : (n > 0 ? "Mettre à jour · " + n : "À jour")
                on: n > 0
                enabled: n > 0 && (win.pc ? !Updates.busy : (!Homelab.running && !Homelab.starting && !Homelab.cleaning && !Homelab.locked))
                onClicked: { if (win.pc) Updates.run(); else Homelab.run(); }
            }
        }
    }

    // ── Onglets PC / Serveurs
    Row {
        id: tabs
        x: win.pad
        y: header.y + header.height + 10 * win.s
        spacing: 8 * win.s
        Chip {
            label: "PC · pacman, AUR, Flatpak"
            on: win.pc
            dot: Updates.running ? Theme.vermLit : "transparent"
            onClicked: { Updates.liveTab = "pc"; Updates.liveFilter = ""; }
        }
        Chip {
            label: "Serveurs · homelab"
            on: !win.pc
            dot: Homelab.running ? Theme.vermLit : "transparent"
            onClicked: { Updates.liveTab = "homelab"; Updates.liveFilter = ""; }
        }
    }

    // « Tout » : retire le filtre du journal
    Chip {
        x: win.width - win.pad - width
        y: tabs.y
        label: "Tout le journal"
        hint: "Affiche le journal complet, sans filtre d'étape"
        on: Updates.liveFilter.length === 0
        onClicked: Updates.liveFilter = ""
    }

    readonly property string kind: win.pc ? "pc" : "hl"
    readonly property var info: win.pc ? UpdateEta.pc : UpdateEta.hl
    readonly property var stepList: win.pc ? Updates.steps : (Homelab.progress || [])

    /** Texte d'état d'une étape : durée écoulée sur durée estimée, durée de la dernière fois, ou estimation. */
    function stateText(step) {
        var key = win.kind + ":" + step.name, st = step.state;
        if (st === "running") return "en cours · " + UpdateEta.exact(UpdateEta.elapsed(key)) + " sur " + UpdateEta.fmt(UpdateEta.est(key));
        if (st === "done") return UpdateEta.last(key) > 0 ? "terminé en " + UpdateEta.exact(UpdateEta.last(key)) : "terminé";
        if (st === "warn") return "terminé, avertissement";
        if (st === "failed") return "échec";
        if (st === "skip") return "ignorée";
        if (st === "down") return "injoignable";
        return "en attente · " + UpdateEta.fmt(UpdateEta.est(key));
    }

    // ── Avancement global : barre continue et temps restant
    Item {
        id: bar
        x: win.pad
        y: tabs.y + tabs.height + 14 * win.s
        width: win.width - 2 * win.pad
        height: 40 * win.s
        Text {
            id: sumLeft
            anchors.left: parent.left
            anchors.top: parent.top
            text: win.active ? Math.round(win.info.frac * 100) + " %  ·  étape " + Math.min(win.info.count, win.info.done + 1) + " sur " + win.info.count
                : (win.info.count > 0 && win.info.done >= win.info.count ? "Terminé" : "Aucune mise à jour en cours")
            color: Theme.cream
            font.family: Theme.fontUi
            font.pixelSize: 12.5 * win.s
            font.weight: Font.DemiBold
            font.features: { "tnum": 1 }
        }
        Text {
            anchors.right: parent.right
            anchors.top: parent.top
            visible: win.active && win.info.remain > 3
            text: "reste " + UpdateEta.fmt(win.info.remain) + "  ·  fin vers " + UpdateEta.endTime(win.info.remain)
            color: Ui.accent
            font.family: Theme.fontUi
            font.pixelSize: 12 * win.s
            font.weight: Font.DemiBold
            font.features: { "tnum": 1 }
        }
        Rectangle {
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.bottom: parent.bottom
            anchors.bottomMargin: 4 * win.s
            height: 6 * win.s
            radius: height / 2
            color: Theme.threadBg
            clip: true
            BarFill {
                width: parent.width * (win.active ? win.info.frac : (win.info.count > 0 && win.info.done >= win.info.count ? 1 : 0))
                height: parent.height
                radius: parent.radius
                Behavior on width { NumberAnimation { duration: 900; easing.type: Easing.OutCubic } }
            }
        }
    }

    // ── Étapes (PC) ou serveurs (homelab), avec leur durée : un clic filtre le journal
    ListView {
        id: stepsView
        x: win.pad
        y: bar.y + bar.height + 8 * win.s
        width: win.width - 2 * win.pad
        readonly property real rowH: (win.pc ? 40 : 36) * win.s
        // Le homelab a 13 serveurs : on en montre 5 à la fois et la liste suit le serveur en cours.
        readonly property int maxRows: win.pc ? 4 : 5
        height: Math.min(Math.max(count, 1), maxRows) * (rowH + spacing) - spacing
        spacing: 6 * win.s
        clip: true
        interactive: count > maxRows
        boundsBehavior: Flickable.StopAtBounds
        model: win.stepList
        onModelChanged: Qt.callLater(function () {
            for (var i = 0; i < win.stepList.length; i++)
                if (win.stepList[i].state === "running") { stepsView.positionViewAtIndex(i, ListView.Contain); break; }
        })
        Text {
            visible: stepsView.count === 0
            anchors.centerIn: parent
            text: win.pc ? "Lance une mise à jour pour voir les étapes" : "Lance la mise à jour des serveurs pour voir l'avancement de chacun"
            color: Theme.faint
            font.family: Theme.fontUi
            font.pixelSize: 11 * win.s
        }
        delegate: Rectangle {
            id: row
            required property var modelData
            readonly property string nm: modelData.name
            readonly property real fr: UpdateEta.stepFrac(win.kind, modelData)
            width: stepsView.width
            height: stepsView.rowH
            radius: Ui.shape(10) * win.s
            color: Updates.liveFilter === nm ? Qt.alpha(Ui.accent, 0.14) : (rowArea.containsMouse ? Ui.tonalHover : Ui.tonal)
            border.width: Updates.liveFilter === nm ? 1.5 : 0
            border.color: Ui.accent
            clip: true
            Rectangle {
                id: rdot
                anchors.left: parent.left
                anchors.leftMargin: 14 * win.s
                anchors.verticalCenter: parent.verticalCenter
                width: 9 * win.s; height: width; radius: width / 2
                color: win.dotOf(row.modelData.state === "down" ? "failed" : row.modelData.state)
            }
            Column {
                anchors.left: rdot.right
                anchors.leftMargin: 12 * win.s
                anchors.right: rstate.left
                anchors.rightMargin: 10 * win.s
                anchors.verticalCenter: parent.verticalCenter
                spacing: 1
                Text {
                    width: parent.width
                    elide: Text.ElideRight
                    text: win.pc ? (Updates.label(row.nm) + (win.pcSubs[row.nm] ? " · " + win.pcSubs[row.nm] : "")) : row.nm
                    color: Theme.cream
                    font.family: Theme.fontUi
                    font.pixelSize: 12 * win.s
                    font.weight: Font.DemiBold
                }
                Text {
                    visible: !win.pc && text.length > 0
                    width: parent.width
                    elide: Text.ElideRight
                    text: row.modelData.detail || ""
                    color: Ui.faintText
                    font.family: Theme.fontUi
                    font.pixelSize: 10 * win.s
                }
            }
            Text {
                id: rstate
                anchors.right: parent.right
                anchors.rightMargin: 14 * win.s
                anchors.verticalCenter: parent.verticalCenter
                text: win.stateText(row.modelData)
                color: row.modelData.state === "running" ? Ui.accent : (row.modelData.state === "failed" || row.modelData.state === "down" ? Theme.stateBad : Theme.subtle)
                font.family: Theme.fontUi
                font.pixelSize: 11 * win.s
                font.features: { "tnum": 1 }
            }
            // Avancement de l'étape en cours : fine barre arrondie DANS la carte, comme la barre générale (26/12/2026 : l'ancien trait
            // collé au bord dépassait des coins arrondis et restait sous les étapes finies ; la pastille et le texte suffisent pour elles).
            Rectangle {
                visible: row.modelData.state === "running"
                anchors.left: rdot.right
                anchors.leftMargin: 12 * win.s
                anchors.right: parent.right
                anchors.rightMargin: 14 * win.s
                anchors.bottom: parent.bottom
                anchors.bottomMargin: 5 * win.s
                height: 3 * win.s
                radius: height / 2
                color: Theme.threadBg
                BarFill {
                    width: parent.width * row.fr
                    height: parent.height
                    radius: parent.radius
                    Behavior on width { NumberAnimation { duration: 900; easing.type: Easing.OutCubic } }
                }
            }
            MouseArea {
                id: rowArea
                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: Updates.liveFilter = (Updates.liveFilter === row.nm ? "" : row.nm)
            }
        }
    }

    // ── Journal en direct
    Rectangle {
        id: logBox
        x: win.pad
        y: stepsView.y + stepsView.height + 12 * win.s
        width: win.width - 2 * win.pad
        height: win.height - y - win.pad
        radius: Ui.rCard
        color: Qt.alpha("black", 0.28)
        border.width: Ui.flat ? 0 : 1
        border.color: Ui.cardRim
        clip: true

        Flickable {
            id: flick
            anchors.fill: parent
            anchors.margins: 10 * win.s
            contentWidth: width
            contentHeight: logTxt.implicitHeight
            boundsBehavior: Flickable.StopAtBounds
            clip: true
            // Calé en bas tant qu'on ne remonte pas : lire une ligne plus haut ne ramène plus de force en bas.
            property bool follow: true
            property bool auto: false
            function toBottom() { auto = true; contentY = Math.max(0, contentHeight - height); auto = false; follow = true; }
            onContentYChanged: if (!auto) follow = contentY >= contentHeight - height - 24
            Text {
                id: logTxt
                width: flick.width
                textFormat: Text.RichText
                text: win.logText.length > 0 ? win.colored(win.logText) : "En attente de la mise à jour…"
                color: win.logText.length > 0 ? Theme.cream : Theme.faint
                font.family: Theme.font
                font.pixelSize: 10 * win.s
                wrapMode: Text.WrapAnywhere
                lineHeight: 1.15
                onTextChanged: Qt.callLater(function () { if (flick.follow) flick.toBottom(); })
            }
        }
        Row {
            anchors.right: parent.right
            anchors.bottom: parent.bottom
            anchors.margins: 8 * win.s
            spacing: 6 * win.s
            Chip {
                visible: !flick.follow
                label: "↓ Bas"
                hint: "Revenir à la dernière ligne et suivre le journal"
                onClicked: flick.toBottom()
            }
            Chip {
                label: "Copier"
                hint: "Copie le journal affiché dans le presse-papiers"
                enabled: win.logText.length > 0
                onClicked: Quickshell.execDetached(["wl-copy", win.logText])
            }
        }
    }
}
