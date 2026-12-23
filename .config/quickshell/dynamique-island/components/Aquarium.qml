pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Wayland
import "../Singletons"

/**
 * Aquarium des abysses avant la veille (22/12/2026, refait en océan profond le même jour) : quand la mascotte s'est endormie
 * (3 min 35 sans toucher au PC, MascotWatch.aquarium), le décor des abysses (components/AbyssScene.qml : rayons pâles,
 * méduses Atolla, cténophores, deux visiteurs des profondeurs) apparaît en fondu jusqu'à l'extinction de l'écran par
 * hypridle (4 min 30). Au premier mouvement, tout file vers le haut et disparaît. Rien pendant un film ou une présentation
 * (inhibiteurs respectés), ni en mode cours. Fenêtre sans souris ni clavier, affichée seulement à ce moment.
 * Interrupteur : Flags.mascotAquarium (Réglages › Apparence › Animations de l'île). Essai : `ipc call dynamique-island mascot aquarium`.
 */
PanelWindow {
    id: w

    required property var modelData

    screen: modelData
    color: "transparent"
    exclusionMode: ExclusionMode.Ignore
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.namespace: "dynamique-island-aquarium"
    WlrLayershell.keyboardFocus: WlrKeyboardFocus.None
    anchors { top: true; left: true; right: true; bottom: true }
    mask: Region {}
    visible: scene.busy

    AbyssScene {
        id: scene
        anchors.fill: parent
        s: w.modelData ? w.modelData.height / 1080 : 1
        on: MascotWatch.aquarium
    }
}
