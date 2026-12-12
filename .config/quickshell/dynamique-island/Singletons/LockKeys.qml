pragma Singleton
import QtQuick
import Quickshell

/**
 * État Verr Maj / Verr Num pour l'OSD (voir surfaces/Osd.qml, kinds
 * "capslock"/"numlock"). Remonté par un bind Hyprland non-consuming
 * (Caps_Lock / Num_Lock — la touche continue de faire son travail normal)
 * qui appelle lock-osd.sh ; celui-ci relit l'état réel via
 * `hyprctl devices -j` puis le pousse ici par IPC (voir shell.qml) — même
 * principe que KbdBacklight.qml : ni Hyprland ni udev n'émettent d'évènement
 * pour ces deux LED, il faut un rapporteur externe.
 */
Singleton {
    id: root

    property bool caps: false
    property bool num: false
    /** Fn Lock (Fn+Échap) : le firmware ne donne pas d'état lisible, on le
     *  déduit en basculant à chaque appui (voir fnlock-osd.sh). */
    property bool fn: false

    /** Émis à CHAQUE rapport (même si la valeur n'a pas changé) : l'OSD
     *  s'affiche toujours, y compris à la désactivation. */
    signal pulse(string kind)
}
