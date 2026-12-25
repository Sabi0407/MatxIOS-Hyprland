import QtQuick
import "../Singletons"

// ── Changer de média : un seul bouton, visible quand au moins deux médias sont actifs. Il montre le logo de l'AUTRE média ;
//    un clic bascule vers lui (avec plus de deux médias : le suivant). Celui qu'on quitte est mis en pause, sauf s'il est
//    muet (il continue alors en silence) : voir Players.switchTo.
Item {
    id: sw
    property real s: 1
    /** Désactivable par la carte hôte (trop petite, ou carte pas encore interactive). */
    property bool allowed: true
    property bool live: true
    readonly property var other: {
        var l = Players.pickable;
        if (l.length < 2) return null;
        var i = l.indexOf(Players.active);
        return l[(i + 1) % l.length];
    }
    visible: allowed && other !== null
    width: 26 * s
    height: 26 * s

    Rectangle {
        anchors.fill: parent
        radius: width / 2
        color: ma.pressed ? Qt.alpha(Theme.cream, 0.24) : (ma.containsMouse ? Qt.alpha(Theme.cream, 0.18) : Qt.alpha(Theme.cream, 0.10))
        border.width: 1
        border.color: Qt.alpha(Theme.cream, 0.28)
        Behavior on color { ColorAnimation { duration: Motion.fast } }
    }
    // Logo monochrome de la marque (même jeu de glyphes que la pastille média), lisible quelle que soit l'appli.
    GlyphIcon {
        anchors.centerIn: parent
        width: 16 * sw.s; height: 16 * sw.s
        forceMaterial: true
        name: (sw.other && Players.brandOf(sw.other)) || "music"
        color: Theme.cream
        stroke: 2
    }
    MouseArea {
        id: ma
        anchors.fill: parent
        hoverEnabled: true
        enabled: sw.live
        cursorShape: Qt.PointingHandCursor
        onClicked: if (sw.other) Players.switchTo(sw.other)
    }
}
