pragma Singleton
import QtQuick
import Quickshell

/**
 * Keyboard backlight state (asus::kbd_backlight, 0..3). Unlike the screen
 * panel's backlight class, the kernel's LED class never emits a uevent on a
 * brightness write (confirmed: `udevadm monitor --subsystem-match=leds`
 * stays silent across a brightnessctl change), so a watcher like
 * Backlight.qml's can't work here. auto-backlight.sh is the sole place this
 * device is ever changed, so it just reports the new level straight over IPC
 * (see shell.qml's "kbd" handler) instead.
 */
Singleton {
    id: root

    property int level: 0
    property int max: 3

    signal changed()

    function report(newLevel, newMax) {
        var mx = newMax > 0 ? newMax : root.max;
        var lvl = Math.max(0, Math.min(mx, newLevel));
        var moved = lvl !== root.level || mx !== root.max;
        root.level = lvl;
        root.max = mx;
        if (moved)
            root.changed();
    }
}
