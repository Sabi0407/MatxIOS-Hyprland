pragma Singleton
import QtQuick
import Quickshell

/**
 * Message à texte libre pour l'OSD (surfaces/Osd.qml, kind « msg »), envoyé par IPC : `ipc call dynamique-island osdMsg
 * <écran> <icône> <texte>`. Sert aux scripts mpv (mode nuit, dialogues…) pour afficher leurs retours dans l'île plutôt
 * que dans le texte brut de mpv. `target` = nom d'écran ; vide = l'écran qui a le focus.
 */
Singleton {
    property string text: ""
    property string icon: ""
    property string target: ""
    /** Émis à chaque message, même identique : l'OSD se réaffiche toujours. */
    signal pulse()
}
