pragma Singleton
import QtQuick
import Quickshell
import "."

/**
 * Docks du bas : taille commune, et docks dont le masquage automatique est coupé (Réglages › Dock). Un dock affiché en
 * permanence reste sur un écran fixe (Réglages › Dock › Écran des docks permanents : le portable ou l'externe ; le seul
 * écran allumé si celui-là est éteint) pour que les fenêtres ne bougent pas quand le focus change d'écran ; DockReserve
 * leur réserve sa place.
 */
Singleton {
    id: root

    /** Docks collés au bord de l'écran (un seul coin arrondi, aucune marge) en Barre seulement ; en Complet et en Bubble ils prennent la forme de l'île : détachés du bord, arrondis partout, même marge. */
    readonly property bool flush: !Flags.dynamicV2 && Flags.mainDisplay !== "minimal"
    readonly property bool floating: !flush
    /** Forme sombre d'un dock masqué : seulement en Barre ; en Complet et en Bubble le dock masqué ne laisse rien à l'écran (le survol du bord l'ouvre toujours). */
    readonly property bool handleVisible: Flags.mainDisplay === "stripmin"
    /** Opacité du fond des docks (carte, capsules, poignées) : un peu transparent, le fond d'écran se devine derrière ; en Material (style Android) jamais transparent. */
    readonly property real fillAlpha: Ui.material ? 1 : 0.82
    /** Fond des docks, capsules et poignées : Material = l'aplat de l'île ; verre liquide = le voile teinté par la bande BASSE du fond d'écran (Ui.dockGlassTop) ; sinon le noir de l'île à `fillAlpha`. */
    readonly property color fill: Ui.material ? Ui.surface : (Ui.liquid ? glass(Flags.opaqueDock) : Qt.alpha(Theme.cardTop, fillAlpha))
    /** Mêmes fonds pour les docks de coin : chacun a son réglage « Transparent / Opaque » (verre liquide). */
    readonly property color fillLeft: Ui.liquid ? glass(Flags.opaqueLeft) : fill
    readonly property color fillRight: Ui.liquid ? glass(Flags.opaqueRight) : fill
    function glass(solid) { var c = Ui.dockGlassTop; return solid ? Qt.rgba(c.r, c.g, c.b, 1) : c; }
    /** Décalage des petites formes de dock masqué (et des capsules) par rapport aux bords : même marge que les docks ouverts, 0 quand ils sont collés. */
    function lift(sc) { return root.floating && sc ? 8 * Flags.gapFor(sc.name) * (sc.height / 1080) * Flags.scaleFor(sc.name) : 0; }
    readonly property var screen: {
        var interne = Flags.dockPinScreen === "interne";
        return Quickshell.screens.find(function (sc) {
            return interne ? /^eDP/.test(sc.name) : !/^eDP/.test(sc.name) && sc.name.indexOf("HEADLESS") !== 0;
        }) || Quickshell.screens[0];
    }
    readonly property bool dock: Flags.dockPinned && Flags.bottomDock
    readonly property bool sound: Flags.soundPinned && Flags.bottomDock
    readonly property bool capture: Flags.capturePinned && Flags.captureCorner
    function zoomFor(sc) {
        var interne = sc !== null && sc !== undefined && /^eDP/.test(sc.name);
        return 1.15 * Math.max(0.5, Math.min(1.5, Flags.dockScale / 100)) * (interne ? Math.max(0.7, Math.min(1.8, Flags.dockInternalScale / 100)) : 1);
    }
}
