pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io

/**
 * Profils en un clic (Réglages › Profils) : chacun règle d'un coup ne pas
 * déranger, veille, profil d'énergie, luminosité, filtre de nuit et effets
 * Hyprland (flou, animations). « Normal » remet tout comme d'habitude
 * (effets : valeurs par défaut de look-defaults.json).
 * Le profil actif est retenu dans Flags.activeProfile.
 */
Singleton {
    id: root

    readonly property var list: [
        { id: "normal", label: "Normal", icon: "computer", blurb: "Tout comme d'habitude" },
        { id: "cours", label: "Cours", icon: "note", blurb: "Ne pas déranger, pas de veille" }
    ]
    readonly property string active: Flags.activeProfile || "normal"
    readonly property string lookHelper: Quickshell.env("HOME") + "/.config/Scripts/quickshell/hypr-look-set.py"

    Process { id: look }

    function apply(id) {
        // Base « normale », puis ce que le profil change.
        var dnd = false, awake = false, energy = "balanced", night = "scheduled", light = -1;
        if (id === "cours") { dnd = true; awake = true; }

        Flags.dnd = dnd;
        Flags.keepAwake = awake;
        Energy.set(energy);
        if (Flags.nightLightMode !== night) NightLight.setMode(night);
        if (light > 0) Devices.setBacklight(light);
        look.command = ["python3", root.lookHelper, "reset-keys", "blur", "animations"];
        look.running = true;
        Flags.activeProfile = id;
    }
}
