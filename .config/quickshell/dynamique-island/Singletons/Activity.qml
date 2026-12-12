pragma Singleton
import QtQuick
import Quickshell

/**
 * Activités en direct pour la Barre fine : un transfert en cours (navigateur, torrents) et son avancement,
 * et le retard de sauvegarde. Partagé entre le filet de progression de l'île (Pill.qml) et le panneau des
 * téléchargements du bord gauche (DownloadsPanel.qml), pour que les deux montrent exactement la même chose.
 */
Singleton {
    id: root

    readonly property bool busy: Downloads.busy || Torrents.running.length > 0

    /** Progression moyenne des transferts dont on connaît la taille (0..1), ou -1 si inconnue. */
    readonly property real progress: {
        var sum = 0, n = 0, i;
        for (i = 0; i < Downloads.active.length; i++) {
            var d = Downloads.active[i];
            if (d.total > 0) { sum += Math.min(1, d.bytes / d.total); n++; }
        }
        for (i = 0; i < Torrents.running.length; i++) { sum += (Torrents.running[i].p || 0); n++; }
        return n > 0 ? sum / n : -1;
    }

    /** Tous les transferts en cours (navigateur, torrents, copies rsync dont la sauvegarde USB, extraction, fusion vidéo) :
     *  [{ name, p: 0..1 ou -1 si inconnue, eta: secondes ou -1 }]. Sert à l'indicateur discret de l'île. */
    readonly property var all: {
        var out = [], i;
        for (i = 0; i < Downloads.active.length; i++) {
            var d = Downloads.active[i];
            if (d.paused || d.failed) continue;
            out.push({ name: d.name || "Téléchargement", p: d.total > 0 ? Math.min(1, d.bytes / d.total) : -1, eta: d.eta >= 0 ? d.eta : -1 });
        }
        for (i = 0; i < Torrents.running.length; i++) {
            var t = Torrents.running[i];
            out.push({ name: t.n || "Torrent", p: t.p !== undefined ? Math.min(1, t.p) : -1, eta: (t.e !== undefined && t.e >= 0 && t.e < 8640000) ? t.e : -1 });
        }
        for (i = 0; i < Copies.items.length; i++) {
            var c = Copies.items[i];
            if (c.exit === null) out.push({ name: c.name || "Copie", p: c.pct >= 0 ? Math.min(1, c.pct / 100) : -1, eta: c.eta >= 0 ? c.eta : -1 });
        }
        if (Archiver.running) out.push({ name: Archiver.currentName || (Archiver.items.length > 0 ? Archiver.items[0].name : "Archive"), p: Archiver.pct >= 0 ? Math.min(1, Archiver.pct / 100) : -1, eta: Archiver.eta >= 0 ? Archiver.eta : -1 });
        if (VideoMerge.running) out.push({ name: "Fusion vidéo", p: VideoMerge.pct >= 0 ? Math.min(1, VideoMerge.pct / 100) : -1, eta: VideoMerge.eta >= 0 ? VideoMerge.eta : -1 });
        return out;
    }
    readonly property int count: all.length
    /** Progression moyenne de tous les transferts dont l'avancement est connu (0..1), -1 sinon. */
    readonly property real allProgress: {
        var sum = 0, n = 0;
        for (var i = 0; i < all.length; i++) if (all[i].p >= 0) { sum += all[i].p; n++; }
        return n > 0 ? sum / n : -1;
    }
    /** Temps restant du dernier transfert à finir (secondes), -1 si aucun n'a d'estimation. */
    readonly property int etaSec: {
        var m = -1;
        for (var i = 0; i < all.length; i++) if (all[i].eta > m) m = all[i].eta;
        return m;
    }
    /** « 3 min », « < 1 min », « 1 h 05 » ; "" sans estimation. */
    readonly property string etaText: {
        var s = etaSec;
        if (s < 0) return "";
        if (s < 60) return "< 1 min";
        if (s < 3600) return Math.round(s / 60) + " min";
        return Math.floor(s / 3600) + " h " + ("0" + Math.round((s % 3600) / 60)).slice(-2);
    }

    /** Nom affiché dans l'île : celui du transfert, ou « N transferts ». */
    readonly property string label: count === 0 ? "" : (count === 1 ? String(all[0].name) : count + " transferts")
    /** Ligne discrète de l'île : « nom  42 % · 3 min » (les parties inconnues sont omises). */
    readonly property string line: {
        if (count === 0) return "";
        var tail = [];
        if (allProgress >= 0) tail.push(Math.round(allProgress * 100) + " %");
        if (etaText.length > 0) tail.push(etaText);
        return label + (tail.length ? "  " + tail.join(" · ") : "");
    }

    /** Sauvegarde en retard de BackupUsb.staleDays jours ou plus, et pas en cours. */
    readonly property bool backupLate: BackupUsb.ageDays >= BackupUsb.staleDays && !BackupUsb.running
}
