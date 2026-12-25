import QtQuick
import "../Singletons"

/**
 * Bloc « Transferts » du centre de contrôle (visible seulement quand quelque chose se télécharge) : le transfert principal
 * (torrent qBittorrent ou téléchargement du navigateur) avec sa progression et son débit, et le nombre total en cours.
 */
CcCard {
    id: blk

    title: "Transferts"
    glyph: "download"

    /** Liste unifiée [{ name, p (0-1), speed (o/s) }]. */
    readonly property var items: {
        var out = [], t = Torrents.running, d = Downloads.active;
        for (var i = 0; i < t.length; i++) out.push({ name: t[i].n, p: t[i].p || 0, speed: t[i].d || 0 });
        for (var j = 0; j < d.length; j++) out.push({ name: d[j].name, p: d[j].total > 0 ? Math.min(1, (d[j].bytes || 0) / d[j].total) : 0, speed: d[j].bps || 0 });
        return out;
    }
    readonly property real totalSpeed: { var v = 0; for (var i = 0; i < items.length; i++) v += items[i].speed; return v; }
    function rate(b) { return b >= 1048576 ? (b / 1048576).toFixed(1) + " Mo/s" : (b >= 1024 ? Math.round(b / 1024) + " Ko/s" : "0 Ko/s"); }
    summary: items.length + (items.length > 1 ? " transferts" : " transfert") + "  ·  " + rate(totalSpeed)

    Item {
        anchors.fill: parent
        visible: blk.items.length > 0
        Text {
            id: nm
            anchors.left: parent.left
            anchors.right: pct.left
            anchors.rightMargin: 8 * blk.s
            anchors.top: parent.top
            text: blk.items.length > 0 ? blk.items[0].name : ""
            color: Theme.cream
            font.family: Theme.font
            font.pixelSize: 10.5 * blk.s
            elide: Text.ElideMiddle
        }
        Text {
            id: pct
            anchors.right: parent.right
            anchors.top: parent.top
            text: blk.items.length > 0 ? Math.round(blk.items[0].p * 100) + " %" : ""
            color: Theme.subtle
            font.family: Theme.font
            font.pixelSize: 10.5 * blk.s
            font.weight: Font.DemiBold
            font.features: { "tnum": 1 }
        }
        Rectangle {
            anchors.bottom: parent.bottom
            width: parent.width
            height: 5 * blk.s
            radius: height / 2
            color: Qt.alpha(Theme.cream, 0.14)
            Rectangle {
                width: Math.max(parent.height, parent.width * (blk.items.length > 0 ? blk.items[0].p : 0))
                height: parent.height
                radius: height / 2
                color: Ui.sliderFill
                Behavior on width { NumberAnimation { duration: Motion.fast } }
            }
        }
    }
}
