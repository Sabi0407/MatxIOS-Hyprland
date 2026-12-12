import QtQuick
import Quickshell
import Quickshell.Wayland

PanelWindow {
    id: root

    property var targetScreen: Quickshell.screens[0]
    property alias contentItem: root.contentItem
    /** Image figée de l'écran : sert de source à la loupe du sélecteur de zone. */
    property alias frozenView: frozen

    screen: targetScreen
    // Transparente : une fenêtre Quickshell est blanche par défaut, et sans animation de calque Hyprland cette fenêtre blanche
    // se retrouvait dans la capture de l'écran figé (fond blanc). Le fond n'est plus opaque qu'une fois l'image reçue.
    color: "transparent"

    anchors {
        left: true
        right: true
        top: true
        bottom: true
    }

    exclusionMode: ExclusionMode.Ignore
    WlrLayershell.layer: WlrLayer.Overlay
    // Nom de calque propre au sélecteur : Hyprland (windowrules.lua) y coupe l'animation de calque et y garde le flou du verre.
    WlrLayershell.namespace: "hyprquickshot"
    // Exclusif : Échap, R/W/S/T, flèches, Espace et Entrée marchent sans cliquer d'abord (fenêtre cachée = non affichée, rien n'est pris).
    WlrLayershell.keyboardFocus: WlrKeyboardFocus.Exclusive

    ScreencopyView {
        id: frozen
        captureSource: root.targetScreen
        anchors.fill: parent
        z: -1
        // Invisible tant que l'image n'est pas reçue : la capture de l'écran ne doit jamais voir la fenêtre de l'outil
        // (sinon l'« écran figé » est une image de la fenêtre elle-même : fond blanc).
        opacity: hasContent ? 1 : 0
    }
}
