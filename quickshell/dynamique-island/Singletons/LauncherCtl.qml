pragma Singleton
import QtQuick
import Quickshell

/**
 * Pont entre l'IPC (shell.qml) et le lanceur : ouvrir directement le sélecteur de fenêtres (Alt+Tab).
 * pending = "switch" quand le lanceur n'est pas encore ouvert ; switchRequest(dir) quand il l'est déjà
 * (nouvel appui sur Alt+Tab : fenêtre suivante, Alt+Maj+Tab : précédente).
 */
Singleton {
    property string pending: ""
    property int dir: 1
    signal switchRequest(int dir)
}
