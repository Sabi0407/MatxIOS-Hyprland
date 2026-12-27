pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Io
import "../Singletons"

/**
 * Fenêtre « Mises à jour en direct » (centrée, ouverte depuis l'île), au dessin de Super+Y : onglets PC (MAJ · pacman, AUR · yay, Flatpak,
 * Nettoyage ; island-update.sh) et Serveurs (homelab ; update-homelab.sh). En haut l'avancement et le temps restant (UpdateEta), puis une case
 * par étape ou serveur : un clic ne montre que sa partie du journal, un second clic montre tout. Le journal se met à jour tout seul et reste
 * calé en bas tant qu'on ne remonte pas ; celui du homelab est mis en phrases. Rien en cours : Vérifier / Mettre à jour. Échap ferme.
 */
Rectangle {
    id: win

    property real s: 1
    signal closeRequested()

    readonly property bool pc: Updates.liveTab !== "homelab"
    readonly property real pad: 20 * s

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
        var bad = String(Theme.stateBad), mid = String(Theme.stateMid), good = String(Theme.stateGood), acc = String(Theme.vermLit);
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

    readonly property string kind: win.pc ? "pc" : "hl"
    readonly property var info: win.pc ? UpdateEta.pc : UpdateEta.hl
    readonly property var stepList: (win.pc ? Updates.steps : Homelab.progress) || []
    readonly property bool finished: !win.active && win.info.count > 0 && win.info.done >= win.info.count
    readonly property var pcSubs: ({ "Système": "pacman", "AUR": "yay" })

    /** Texte d'état d'une étape : durée écoulée sur durée estimée, durée de la dernière fois, ou estimation. */
    function stateText(step) {
        var key = win.kind + ":" + step.name, st = step.state;
        if (st === "running") return UpdateEta.exact(UpdateEta.elapsed(key)) + " sur " + UpdateEta.fmt(UpdateEta.est(key));
        if (st === "done") return UpdateEta.last(key) > 0 ? "Terminé en " + UpdateEta.exact(UpdateEta.last(key)) : "Terminé";
        if (st === "warn") return "Terminé, avertissement";
        if (st === "failed") return "Échec";
        if (st === "skip") return "Ignoré";
        if (st === "down") return "Injoignable";
        return "En attente · " + UpdateEta.fmt(UpdateEta.est(key));
    }
    function stateInk(st) { return st === "failed" || st === "down" ? Theme.stateBad : st === "warn" ? Theme.stateMid : st === "running" ? Theme.cream : Theme.subtle; }
    function showTab(id) { Updates.liveTab = id; Updates.liveFilter = ""; }

    /** Texte cliquable d'un titre (Copier, Tout afficher). */
    component Lien: Text {
        id: lien
        signal clicked()
        color: lienArea.containsMouse ? Theme.cream : Theme.subtle
        font.family: Theme.font
        font.pixelSize: 10.5 * win.s
        font.weight: Font.Medium
        MouseArea {
            id: lienArea
            anchors.fill: parent
            anchors.margins: -6 * win.s
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: lien.clicked()
        }
    }
    component Valeur: Text {
        elide: Text.ElideRight
        color: Theme.subtle
        font.family: Theme.font
        font.pixelSize: 10.5 * win.s
        font.weight: Font.Medium
        font.features: { "tnum": 1 }
    }

    Column {
        id: top
        x: win.pad
        y: win.pad
        width: win.width - 2 * win.pad
        spacing: 8 * win.s

        PageHead {
            s: win.s
            title: "MISES À JOUR EN DIRECT"
            action: "Fermer"
            onActed: win.closeRequested()
        }

        Item {
            width: parent.width
            height: 28 * win.s
            ChipBar {
                s: win.s
                model: [["pc", Updates.running ? "PC · en cours" : "PC"], ["homelab", Homelab.running ? "Serveurs · en cours" : "Serveurs"]]
                value: win.pc ? "pc" : "homelab"
                onPicked: (v) => win.showTab(v)
            }
            // Rien ne tourne : on peut chercher et lancer d'ici.
            Row {
                visible: !win.active
                anchors.right: parent.right
                height: parent.height
                spacing: 6 * win.s
                CaseChoix {
                    s: win.s
                    width: 84 * win.s
                    height: parent.height
                    radius: 10 * win.s
                    clickable: win.pc ? !Updates.busy : !Homelab.busy
                    opacity: clickable ? 1 : 0.4
                    label: "Vérifier"
                    onClicked: { if (win.pc) Updates.check(); else Homelab.check(); }
                }
                CaseChoix {
                    readonly property int n: win.pc ? Updates.count : Homelab.toUpdate
                    readonly property bool locked: !win.pc && Homelab.locked
                    s: win.s
                    width: (locked ? 150 : n > 0 ? 134 : 84) * win.s
                    height: parent.height
                    radius: 10 * win.s
                    lit: n > 0 && !locked
                    clickable: n > 0 && (win.pc ? !Updates.busy : (!Homelab.running && !Homelab.starting && !Homelab.cleaning && !Homelab.locked))
                    opacity: clickable ? 1 : 0.4
                    label: locked ? "Clé SSH verrouillée" : n > 0 ? "Mettre à jour · " + n : "À jour"
                    onClicked: { if (win.pc) Updates.run(); else Homelab.run(); }
                }
            }
        }

        // ── Avancement : étape en cours, temps restant, dernière ligne reçue
        Case {
            width: parent.width
            height: (win.active ? 70 : 40) * win.s
            s: win.s
            Text {
                id: sumLeft
                anchors.left: parent.left
                anchors.leftMargin: 14 * win.s
                y: 12 * win.s
                text: win.active ? Math.round(win.info.frac * 100) + " % · étape " + Math.min(win.info.count, win.info.done + 1) + " sur " + win.info.count
                    : (win.finished ? "Terminé" : "Aucune mise à jour en cours")
                color: Theme.cream
                font.family: Theme.font
                font.pixelSize: 13 * win.s
                font.weight: Font.DemiBold
                font.features: { "tnum": 1 }
            }
            Valeur {
                anchors.left: sumLeft.right
                anchors.leftMargin: 14 * win.s
                anchors.right: parent.right
                anchors.rightMargin: 14 * win.s
                anchors.baseline: sumLeft.baseline
                horizontalAlignment: Text.AlignRight
                text: !win.active ? win.pLine
                    : win.info.remain > 3 ? "reste " + UpdateEta.fmt(win.info.remain) + " · fin vers " + UpdateEta.endTime(win.info.remain) : ""
            }
            Valeur {
                visible: win.active
                x: 14 * win.s
                y: 32 * win.s
                width: parent.width - 28 * win.s
                text: (win.pc ? Updates.stepLabel : "Homelab") + (win.pLine.length ? " · " + win.pLine : "")
            }
            Jauge {
                visible: win.active
                x: 14 * win.s
                y: 54 * win.s
                width: parent.width - 28 * win.s
                s: win.s
                frac: win.info.frac
            }
        }

        // ── Étapes (PC) ou serveurs (homelab) : un clic filtre le journal
        ListView {
            id: steps
            readonly property real rowH: 36 * win.s
            // Le homelab a 13 serveurs : on en montre 5 à la fois et la liste suit celui qui est en cours.
            readonly property int maxRows: win.pc ? 4 : 5
            visible: win.stepList.length > 0
            width: parent.width
            height: Math.min(win.stepList.length, maxRows) * (rowH + spacing) - spacing
            spacing: 6 * win.s
            clip: true
            interactive: count > maxRows
            boundsBehavior: Flickable.StopAtBounds
            model: ScriptModel { values: win.stepList; objectProp: "name" }
            readonly property int current: win.stepList.findIndex(x => x.state === "running")
            onCurrentChanged: Qt.callLater(() => { if (steps.current >= 0) steps.positionViewAtIndex(steps.current, ListView.Contain); })
            delegate: Case {
                id: row
                required property var modelData
                readonly property string nm: modelData.name
                readonly property bool running: modelData.state === "running"
                readonly property string more: (win.pc ? win.pcSubs[nm] : modelData.detail) || ""
                s: win.s
                width: steps.width
                height: steps.rowH
                radius: 14 * win.s
                clickable: true
                lit: Updates.liveFilter === nm
                onClicked: Updates.liveFilter = lit ? "" : nm

                Text {
                    id: rowName
                    anchors.left: parent.left
                    anchors.leftMargin: 14 * win.s
                    anchors.verticalCenter: parent.verticalCenter
                    anchors.verticalCenterOffset: row.running ? -3 * win.s : 0
                    text: win.pc ? Updates.label(row.nm) : row.nm
                    color: Theme.cream
                    font.family: Theme.font
                    font.pixelSize: 11.5 * win.s
                    font.weight: Font.DemiBold
                }
                Valeur {
                    anchors.left: rowName.right
                    anchors.leftMargin: 8 * win.s
                    anchors.right: rowState.left
                    anchors.rightMargin: 12 * win.s
                    anchors.baseline: rowName.baseline
                    text: row.more
                    color: row.lit ? Qt.alpha(Theme.cream, 0.85) : Theme.subtle
                }
                Valeur {
                    id: rowState
                    anchors.right: parent.right
                    anchors.rightMargin: 14 * win.s
                    anchors.baseline: rowName.baseline
                    text: win.stateText(row.modelData)
                    color: row.lit ? Theme.cream : win.stateInk(row.modelData.state)
                }
                Jauge {
                    visible: row.running
                    anchors.left: parent.left
                    anchors.right: parent.right
                    anchors.bottom: parent.bottom
                    anchors.leftMargin: 14 * win.s
                    anchors.rightMargin: 14 * win.s
                    anchors.bottomMargin: 5 * win.s
                    height: 3 * win.s
                    s: win.s
                    frac: UpdateEta.stepFrac(win.kind, row.modelData)
                }
            }
        }

        PageHead {
            s: win.s
            title: "JOURNAL"
            info: Updates.liveFilter.length === 0 ? "" : win.pc ? Updates.label(Updates.liveFilter) : Updates.liveFilter
            Lien { visible: Updates.liveFilter.length > 0; text: "Tout afficher"; onClicked: Updates.liveFilter = "" }
            Lien { visible: win.logText.length > 0; text: "Copier"; onClicked: Quickshell.execDetached(["wl-copy", "--", win.logText]) }
        }
    }

    // ── Journal en direct
    Case {
        x: win.pad
        y: top.y + top.height + 8 * win.s
        width: win.width - 2 * win.pad
        height: win.height - y - win.pad
        s: win.s

        Flickable {
            id: flick
            anchors.fill: parent
            anchors.margins: 14 * win.s
            anchors.topMargin: 12 * win.s
            anchors.bottomMargin: 12 * win.s
            contentWidth: width
            contentHeight: logTxt.implicitHeight
            boundsBehavior: Flickable.StopAtBounds
            clip: true
            // Calé en bas tant qu'on ne remonte pas : lire une ligne plus haut ne ramène plus de force en bas.
            property bool follow: true
            property bool auto: false
            function toBottom() { auto = true; contentY = Math.max(0, contentHeight - height); auto = false; follow = true; }
            onContentYChanged: if (!auto) follow = contentY >= contentHeight - height - 24
            onHeightChanged: if (follow) toBottom()
            Text {
                id: logTxt
                width: flick.width
                textFormat: Text.RichText
                text: win.logText.length > 0 ? win.colored(win.logText) : "En attente de la mise à jour…"
                color: win.logText.length > 0 ? Theme.cream : Theme.subtle
                font.family: Theme.font
                font.pixelSize: 10.5 * win.s
                wrapMode: Text.WrapAnywhere
                lineHeight: 1.15
                onTextChanged: Qt.callLater(function () { if (flick.follow) flick.toBottom(); })
            }
        }
        CaseChoix {
            visible: !flick.follow
            anchors.right: parent.right
            anchors.bottom: parent.bottom
            anchors.margins: 10 * win.s
            width: 96 * win.s
            height: 28 * win.s
            radius: 10 * win.s
            s: win.s
            lit: true
            label: "Dernière ligne"
            onClicked: flick.toBottom()
        }
    }
}
