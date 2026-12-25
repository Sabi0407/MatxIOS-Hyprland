pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Services.Pipewire

/**
 * Sons du système (Réglages › Son) : thème freedesktop joué par pw-play, au
 * volume Flags.soundLevel. Chaque son a son interrupteur :
 *  - notification (message, ou message instantané pour une messagerie) ;
 *  - capture d'écran (Shot) ;
 *  - chargeur branché / débranché (Battery) ;
 *  - retour sonore quand le volume change (touches ou molette).
 * Rien ne sonne en mode ne pas déranger, sauf le retour du volume.
 */
Singleton {
    id: root

    readonly property string dir: "/usr/share/sounds/freedesktop/stereo/"

    function play(name, force) {
        if (!force && Flags.dnd) return;
        Quickshell.execDetached(["env", "LC_NUMERIC=C", "pw-play", "--volume", String(Math.max(0.05, Flags.soundLevel)), root.dir + name + ".oga"]);
    }

    function notify(messenger) {
        if (Flags.soundNotif) root.play(messenger ? "message-new-instant" : "message");
    }

    // Capture d'écran
    Connections {
        target: Shot
        function onLastTsChanged() { if (Flags.soundCapture && Shot.ready) root.play("screen-capture"); }
    }

    // Chargeur
    property bool _wasCharging: Battery.charging
    Connections {
        target: Battery
        function onChargingChanged() {
            if (Battery.charging === root._wasCharging) return;
            root._wasCharging = Battery.charging;
            if (Flags.soundPower) root.play(Battery.charging ? "power-plug" : "power-unplug");
        }
    }

    // Volume : un « tic » après chaque changement (regroupés sur 150 ms).
    readonly property var sink: Pipewire.defaultAudioSink
    PwObjectTracker { objects: root.sink ? [root.sink] : [] }
    property real _lastVol: -1
    Connections {
        target: root.sink && root.sink.audio ? root.sink.audio : null
        function onVolumeChanged() {
            var v = root.sink.audio.volume;
            if (root._lastVol >= 0 && Math.abs(v - root._lastVol) > 0.004 && Flags.soundVolume) volTick.restart();
            root._lastVol = v;
        }
    }
    Timer { id: volTick; interval: 150; onTriggered: root.play("audio-volume-change", true) }
}
