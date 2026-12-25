import QtQuick
import "../Singletons"

/**
 * Pile d'activités : quand plusieurs transferts tournent en même temps
 * (téléchargement du navigateur, torrents, export Telegram, copie), ils
 * fusionnent dans cette capsule au lieu de s'aligner autour de l'horloge.
 *   anneau : progression commune (moyenne des activités dont on connaît le
 *            %), nombre d'activités au centre ;
 *   ×      : ferme d'un coup les activités terminées / en échec ;
 *   texte  : « Terminé » seulement quand tout est fini ; sinon rien (le détail apparaît au survol, en éventail).
 * Au survol, Pill.qml déploie les vraies bulles en éventail juste dessous
 * (stackOpen) ; elles se replient quand la souris s'en va.
 */
Capsule {
    id: sb

    /** Activités empilées, dans l'ordre : "task" (GitHub, clé USB, MAJ, homelab), "xfer" (transferts), "dl", "tor", "copy",
     *  "backup" (rappel, sans progression). */
    property var ids: []
    // Une activité qui entre dans le tiroir : petit rebond, quand la bulle qui vole l'atteint.
    property int _lastCount: 0
    onIdsChanged: { if (ids.length > _lastCount && _lastCount > 0 && !Flags.reduceMotion) gulp.restart(); _lastCount = ids.length; }
    SequentialAnimation {
        id: gulp
        PauseAnimation { duration: Motion.ms(420) }
        NumberAnimation { target: sb; property: "scale"; to: 1.18; duration: Motion.ms(140); easing.type: Easing.OutCubic }
        NumberAnimation { target: sb; property: "scale"; to: 1; duration: Motion.ms(260); easing.type: Easing.OutBack }
    }
    /** Éventail ouvert (pour la flèche). */
    property bool open: false

    function progressOf(id) {
        if (id === "task") return ArchMenu.tagState === 1 ? ArchMenu.tagFrac : (ArchMenu.tagState > 1 ? 1 : -1);
        if (id === "xfer") return Activity.allProgress;
        if (id === "dl") {
            if (Downloads.done !== null) return 1;
            var b = 0, t = 0;
            for (var i = 0; i < Downloads.active.length; i++) {
                var d = Downloads.active[i];
                if (d.total > 0) { b += d.bytes; t += d.total; }
            }
            return t > 0 ? b / t : -1;
        }
        if (id === "tor") {
            if (!Torrents.busy && Torrents.done !== null) return 1;
            var done = 0, size = 0;
            for (var j = 0; j < Torrents.active.length; j++) {
                var x = Torrents.active[j];
                done += (x.s || 0) * x.p; size += x.s || 0;
            }
            return size > 0 ? done / size : -1;
        }
        if (id === "copy") {
            var c = Copies.cur;
            if (!c) return -1;
            if (c.exit === 0) return 1;
            return c.pct !== undefined && c.pct !== null ? c.pct / 100 : -1;
        }
        return -1;
    }
    function stateOf(id) {
        if (id === "task") return ArchMenu.tagState === 2 ? "done" : (ArchMenu.tagState === 3 ? "fail" : "run");
        if (id === "dl") return Downloads.failed !== null && !Downloads.busy ? "fail" : (Downloads.done !== null && !Downloads.busy ? "done" : "run");
        if (id === "tor") return !Torrents.busy && Torrents.done !== null ? "done" : "run";
        if (id === "copy") {
            var c = Copies.cur;
            return c && c.exit === 0 ? "done" : (c && c.exit !== null && c.exit !== undefined ? "fail" : "run");
        }
        return "run";
    }
    /** Ferme une activité terminée ou en échec, directement depuis la pile
     *  (sans passer par l'éventail). */
    function dismiss(id) {
        if (id === "task") ArchMenu.resShown = false;
        else if (id === "dl") Downloads.dismiss();
        else if (id === "tor") Torrents.done = null;
        else if (id === "copy") Copies.dismiss(Copies.cur);
    }
    function labelOf(id) {
        return { task: ArchMenu.tagText || "Tâche", xfer: "Transferts", dl: "Téléchargement", tor: "Torrents",
                 copy: Copies.cur ? Copies.cur.name : "Copie", backup: "Sauvegarde" }[id] || "";
    }
    readonly property real speed: {
        var v = 0;
        if (ids.indexOf("dl") >= 0) for (var i = 0; i < Downloads.active.length; i++) v += Downloads.active[i].bps || 0;
        if (ids.indexOf("tor") >= 0) v += Torrents.totalSpeed;
        if (ids.indexOf("copy") >= 0 && Copies.cur) v += Copies.cur.bps || 0;
        return v;
    }
    readonly property real progress: {
        var sum = 0, n = 0;
        for (var i = 0; i < ids.length; i++) {
            var p = progressOf(ids[i]);
            if (p >= 0) { sum += Math.min(1, p); n++; }
        }
        return n > 0 ? sum / n : -1;
    }
    /** Activités finies ou en échec (fermables d'un clic sur ×). */
    readonly property var closableIds: ids.filter(function (id) { var st = sb.stateOf(id); return st === "done" || st === "fail"; })
    readonly property bool allDone: ids.length > 0 && ids.every(function (id) { return sb.stateOf(id) === "done"; })

    // Anneau seul : marges égales de chaque côté (le rang commence à 5) ; avec « Terminé » ou ×, un peu plus à droite.
    width: row.implicitWidth + (allDone || closableIds.length > 0 ? 16 : 10) * s
    Behavior on width { NumberAnimation { duration: Motion.fast; easing.type: Motion.easeStandard } }

    Row {
        id: row
        x: 5 * sb.s
        height: sb.baseH
        spacing: 7 * sb.s

        // Anneau commun + nombre d'activités
        Item {
            anchors.verticalCenter: parent.verticalCenter
            width: 20 * sb.s
            height: 20 * sb.s
            Canvas {
                id: ring
                anchors.fill: parent
                property real p: sb.progress
                property color fg: sb.allDone ? Theme.stateGood : Theme.vermLit
                property color bg: Theme.threadBg
                /** Style Material : l'arc de progression ondule tant que l'activité tourne, et se pose une fois tout fini. */
                readonly property bool mat: Ui.material
                property real amp: mat && !sb.allDone && Flags.mainDisplay !== "minimal" ? 0.8 * sb.s : 0   // Bubble : arc lisse
                property real phase: 0
                Behavior on amp { NumberAnimation { duration: Motion.morph; easing.type: Easing.OutCubic } }
                // Onde fixe : plus d'animation continue (demande du 31/10/2026).
                onPhaseChanged: requestPaint()
                onAmpChanged: requestPaint()
                onPChanged: requestPaint()
                onFgChanged: requestPaint()
                onPaint: {
                    var ctx = getContext("2d"), r = width / 2 - (mat ? 2.6 : 1.6) * sb.s;
                    ctx.reset();
                    ctx.lineWidth = 2.2 * sb.s;
                    ctx.lineCap = "round";
                    ctx.strokeStyle = bg;
                    ctx.beginPath(); ctx.arc(width / 2, height / 2, r, 0, 2 * Math.PI); ctx.stroke();
                    if (p > 0) {
                        ctx.strokeStyle = fg;
                        ctx.beginPath();
                        var a1 = -Math.PI / 2 + 2 * Math.PI * Math.min(1, p);
                        if (amp > 0.05) {
                            var steps = Math.max(8, Math.ceil(Math.min(1, p) * 120));
                            for (var i = 0; i <= steps; i++) {
                                var a = -Math.PI / 2 + (a1 + Math.PI / 2) * i / steps;
                                var rr = r + amp * Math.sin(7 * (a + Math.PI / 2) - phase);
                                if (i === 0) ctx.moveTo(width / 2 + rr * Math.cos(a), height / 2 + rr * Math.sin(a));
                                else ctx.lineTo(width / 2 + rr * Math.cos(a), height / 2 + rr * Math.sin(a));
                            }
                        } else {
                            ctx.arc(width / 2, height / 2, r, -Math.PI / 2, a1);
                        }
                        ctx.stroke();
                    }
                }
                // Progression inconnue : petit arc qui tourne
                // (arc de progression inconnue : fixe, ne tourne plus)
            }
            Text {
                anchors.centerIn: parent
                text: sb.ids.length
                color: Theme.cream
                font.family: Theme.font
                font.pixelSize: 10 * sb.s
                font.weight: Font.Bold
                font.features: { "tnum": 1 }
            }
        }

        Text {
            anchors.verticalCenter: parent.verticalCenter
            visible: sb.allDone
            text: "Terminé"
            color: sb.allDone ? Theme.stateGood : Theme.subtle
            font.family: Theme.font
            font.pixelSize: 10.5 * sb.s
            font.features: { "tnum": 1 }
        }
        // × : ferme d'un coup les activités terminées ou en échec
        Item {
            visible: sb.closableIds.length > 0
            anchors.verticalCenter: parent.verticalCenter
            width: 16 * sb.s
            height: 16 * sb.s
            GlyphIcon {
                anchors.centerIn: parent
                width: 10 * sb.s
                height: 10 * sb.s
                name: "close"
                color: closeArea.containsMouse ? Theme.cream : Theme.iconDim
                stroke: 2
            }
            MouseArea {
                id: closeArea
                anchors.fill: parent
                anchors.margins: -4 * sb.s
                enabled: sb.shown
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: sb.closableIds.forEach(function (id) { sb.dismiss(id); })
            }
            Tooltip {
                s: sb.s
                placement: "below"
                title: "Fermer : " + sb.closableIds.map(function (id) { return sb.labelOf(id); }).join(", ")
                show: closeArea.containsMouse
            }
        }
    }
}
