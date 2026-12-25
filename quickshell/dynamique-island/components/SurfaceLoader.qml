import QtQuick

/**
 * Chargeur d'une surface du centre de l'île (Pill.qml) : remplace les blocs Loader recopiés pour chaque surface.
 * Inactif au départ (Pill l'active à l'ouverture et la mémoire le décharge ensuite, voir unloadIdleMs) ; la surface reçoit
 * l'échelle, son état ouvert et la progression du morphing, plus d'éventuelles liaisons propres (`extra`).
 *   host        : l'île (Pill) — requestClose / requestSurface / s / settingsScale / morphCloseness
 *   file        : nom du fichier dans surfaces/, sans .qml
 *   isOpen      : liaison vers le booléen d'ouverture de cette surface
 *   settings    : vraie pour la famille Réglages (échelle s × settingsScale)
 *   extra       : { propriété: function () { return … } } liées en plus
 *   closeSignal : relier requestClose de la surface (faux pour Vue d'ensemble et Calendrier, qui n'en ont pas besoin)
 *   surfaceSignal : relier requestSurface (navigation entre surfaces de la famille Réglages)
 */
Loader {
    id: ld

    property var host
    property string file: ""
    property bool isOpen: false
    property bool settings: false
    property var extra: ({})
    property bool closeSignal: true
    property bool surfaceSignal: false

    active: false
    anchors.fill: parent
    // Pendant que la boîte grandit ou rétrécit, rien ne doit dépasser dessous.
    clip: host ? host.morphing : false

    Component.onCompleted: {
        var props = {
            s: Qt.binding(function () { return ld.settings ? ld.host.s * ld.host.settingsScale : ld.host.s; }),
            open: Qt.binding(function () { return ld.isOpen; }),
            morphCloseness: Qt.binding(function () { return ld.host.morphCloseness; })
        };
        for (var k in ld.extra)
            props[k] = Qt.binding(ld.extra[k]);
        setSource(Qt.resolvedUrl("../surfaces/" + ld.file + ".qml"), props);
    }
    onLoaded: {
        if (ld.closeSignal)
            item.requestClose.connect(function () { ld.host.requestClose(); });
        if (ld.surfaceSignal)
            item.requestSurface.connect(function (name) { ld.host.requestSurface(name); });
    }
}
