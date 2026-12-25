pragma Singleton
import QtQuick
import Quickshell

/**
 * Modes d'usage (Réglages › Accueil) : un clic règle plusieurs interrupteurs à la fois.
 *  Normal : tout redevient comme d'habitude (Ne pas déranger, présentation et garder éveillé coupés, filtre de nuit selon l'horaire).
 *  Travail : Ne pas déranger (les urgentes passent), filtre de nuit coupé.
 *  Film : présentation (Ne pas déranger + écran gardé éveillé), filtre de nuit coupé.
 *  Nuit : filtre de nuit allumé, Ne pas déranger.
 * Le dernier mode choisi est mémorisé (Flags.activeMode) pour être mis en évidence.
 */
Singleton {
    id: root

    readonly property var list: [
        { id: "normal",  label: "Normal",  icon: "home",   about: "Tout redevient comme d'habitude" },
        { id: "travail", label: "Travail", icon: "wrench", about: "Ne pas déranger, filtre de nuit coupé" },
        { id: "film",    label: "Film",    icon: "play",   about: "Ne pas déranger, écran gardé éveillé" },
        { id: "nuit",    label: "Nuit",    icon: "moon",   about: "Filtre de nuit et Ne pas déranger" }
    ]

    function night(on) {
        if (NightLight.available && NightLight.warmNow !== on) NightLight.toggleNow();
    }

    /** Annonce le mode dans l'île (OSD à texte libre) : « Mode Film · Ne pas déranger, écran gardé éveillé ». Se réaffiche à chaque appel. */
    function announce(id) {
        for (var k = 0; k < root.list.length; k++) {
            var m = root.list[k];
            if (m.id !== id) continue;
            OsdMsg.text = "Mode " + m.label + "  ·  " + m.about;
            OsdMsg.icon = m.icon;
            OsdMsg.target = "";
            OsdMsg.pulse();
            return;
        }
    }
    /** Mode actuel (Normal quand rien n'est mémorisé). */
    readonly property string current: Flags.activeMode === "" ? "normal" : Flags.activeMode
    function info(id) {
        for (var k = 0; k < root.list.length; k++) if (root.list[k].id === id) return root.list[k];
        return root.list[0];
    }
    /** Mode suivant (Normal, Travail, Film, Nuit, puis Normal) : un appui, un mode de plus, annoncé dans l'île. */
    function next() {
        var i = 0;
        for (var k = 0; k < root.list.length; k++) if (root.list[k].id === root.current) i = k;
        root.apply(root.list[(i + 1) % root.list.length].id);
    }

    function apply(id) {
        if (id === "normal") {
            Presentation.stop();
            Flags.dnd = false;
            Flags.keepAwake = false;
            if (NightLight.ovrActive) NightLight.clearOverride();
        } else if (id === "travail") {
            Presentation.stop();
            Flags.dnd = true;
            root.night(false);
        } else if (id === "film") {
            Presentation.start(true);
            root.night(false);
        } else if (id === "nuit") {
            Presentation.stop();
            Flags.dnd = true;
            root.night(true);
        } else return;
        Flags.activeMode = id === "normal" ? "" : id;
        root.announce(id);
    }
}
