pragma Singleton
// Cadence commune des petites animations de lecture (anneau, pochette, barres) : 20 images par seconde au total,
// au lieu d'une image par minuteur, et seulement pendant que quelque chose joue.
import QtQuick
import Quickshell

Singleton {
    id: root
    signal tick()
    Timer {
        interval: 50
        repeat: true
        running: !Flags.reduceMotion && (Players.has ? Players.playing : (JellyNow.active && !JellyNow.paused))
        onTriggered: root.tick()
    }
}
