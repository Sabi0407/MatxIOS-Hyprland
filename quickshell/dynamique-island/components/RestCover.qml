// Petite pochette arrondie de la lecture en cours, à gauche de l'heure au repos (Complet).
import QtQuick
import Quickshell.Widgets
import "../Singletons"

ClippingRectangle {
    id: root
    property real s: 1
    width: 20 * s
    height: width
    radius: 6 * s
    color: Theme.tileBg

    Image {
        id: art
        anchors.fill: parent
        source: Players.has ? Players.artUrl : JellyNow.art
        sourceSize: Qt.size(Math.ceil(width * 2), Math.ceil(height * 2))
        fillMode: Image.PreserveAspectCrop
        asynchronous: true
    }
    // Pas de pochette : l'icône de l'appli qui joue.
    Image {
        anchors.fill: parent
        anchors.margins: 3 * root.s
        visible: art.status !== Image.Ready
        source: Players.has ? Players.appIconFor(Players.active) : ""
        sourceSize: Qt.size(Math.ceil(width * 2), Math.ceil(height * 2))
        fillMode: Image.PreserveAspectFit
        asynchronous: true
    }
}
