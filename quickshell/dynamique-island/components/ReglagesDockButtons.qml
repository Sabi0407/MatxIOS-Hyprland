pragma ComponentBehavior: Bound

import QtQuick
import "../Singletons"

/**
 * Réglages › Île › Dock du bas › Boutons du dock : choisir les boutons du dock et leur ordre (flag dockLayout, lu par BottomDock).
 * Une ligne par bouton : monter / descendre (boutons présents seulement) et interrupteur d'affichage. Les boutons masqués
 * restent listés en bas, prêts à être remis.
 */
ReglagesGroupe {
    id: grp

    title: "Boutons et ordre"

    readonly property var catalog: ({
        moon: { name: "Mode nuit", icon: "moon", sub: "Filtre de lumière chaude (hyprsunset) · clic droit : réglages" },
        power: { name: "Alimentation", icon: "shutdown", sub: "Verrouiller, veille, session, redémarrer, éteindre" },
        energie: { name: "Profils d'énergie", icon: "gauge", sub: "Économie · Équilibré · Performance (petite carte)" },
        ecrans: { name: "Modes d'écran", icon: "monitor", sub: "Étendre · Dupliquer · Externe seul · Portable seul (petite carte, grisée sans écran externe)" },
        terminal: { name: "Terminal", icon: "terminal", sub: "Ouvre kitty" },
        clipboard: { name: "Presse-papier", icon: "clipboard", sub: "Historique de l'île" },
        capture: { name: "Capture d'écran", icon: "camera", sub: "Clic : sélecteur · clic droit : enregistrer" },
        dnd: { name: "Ne pas déranger", icon: "dnd", sub: "Coupe les toasts et les sons" },
        phonebox: { name: "PhoneBox", icon: "phone", sub: "Démarre / arrête le panneau du téléphone (service phonebox) ; allumé = actif" },
        tray: { name: "Applis en arrière-plan", icon: "tray", sub: "Icônes de la zone de notification (Signal, Telegram…) avec leur nombre ; un bouton Quitter par appli (arrêt propre). Absent quand il n'y en a aucune" },
        maj: { name: "Mises à jour", icon: "arch", sub: "Système · Homelab · Vérifier, en un seul bouton ; point rouge sur le homelab quand une clé SSH manque (clic : saisir les phrases)" },
        cours: { name: "Mode cours", icon: "home", sub: "Profils Cours seulement" },
        more: { name: "Plus (menu …)", icon: "grid", sub: "Range Terminal, Presse-papier, Capture et vos lanceurs dans un petit menu au lieu de la rangée" }
    })
    /** Lanceurs personnalisés (voir Réglages › Dock › Lanceurs) : [{ id, name, icon, cmd }]. */
    readonly property var customs: {
        try { var a = JSON.parse(Flags.dockCustom || "[]"); return Array.isArray(a) ? a : []; } catch (e) { return []; }
    }
    readonly property var allKeys: ["moon", "power", "energie", "ecrans", "terminal", "clipboard", "capture", "dnd", "phonebox", "tray", "maj", "cours", "more"]
        .concat(customs.map(function (c) { return "c:" + c.id; }))
    function info(k) {
        if (k.indexOf("c:") === 0) {
            for (var i = 0; i < customs.length; i++)
                if ("c:" + customs[i].id === k)
                    return { name: customs[i].name || customs[i].cmd, icon: customs[i].icon || "grid", sub: "Lanceur · " + customs[i].cmd };
            return { name: k, icon: "grid", sub: "" };
        }
        return catalog[k];
    }
    readonly property var enabledKeys: {
        var out = [], seen = {}, parts = String(Flags.dockLayout || "").split(",");
        for (var i = 0; i < parts.length; i++) {
            var k = parts[i].trim();
            if (allKeys.indexOf(k) >= 0 && !seen[k]) { seen[k] = true; out.push(k); }
        }
        return out;
    }
    readonly property var ordered: enabledKeys.concat(allKeys.filter(function (k) { return enabledKeys.indexOf(k) < 0; }))

    function save(list) { Flags.dockLayout = list.join(","); }
    function toggle(k) {
        var l = enabledKeys.slice(), i = l.indexOf(k);
        if (i >= 0) l.splice(i, 1); else l.push(k);
        save(l);
    }
    function move(k, d) {
        var l = enabledKeys.slice(), i = l.indexOf(k), j = i + d;
        if (i < 0 || j < 0 || j >= l.length) return;
        l.splice(i, 1);
        l.splice(j, 0, k);
        save(l);
    }
    function reset() { Flags.dockLayout = "moon,power,tray,maj,more,terminal,clipboard,capture"; }

    Repeater {
        model: grp.ordered
        delegate: SettingsRow {
            id: line
            required property string modelData
            required property int index
            readonly property bool on: grp.enabledKeys.indexOf(modelData) >= 0
            readonly property int pos: grp.enabledKeys.indexOf(modelData)
            name: grp.info(modelData).name
            icon: grp.info(modelData).icon
            sub: grp.info(modelData).sub
            Row {
                spacing: 6
                ReglagesBouton {
                    icon: "arrow-up"
                    visible: line.on
                    enabled: line.pos > 0
                    onClicked: grp.move(line.modelData, -1)
                }
                ReglagesBouton {
                    icon: "arrow-down"
                    visible: line.on
                    enabled: line.pos >= 0 && line.pos < grp.enabledKeys.length - 1
                    onClicked: grp.move(line.modelData, 1)
                }
                LinkToggle { on: line.on; onToggled: grp.toggle(line.modelData) }
            }
        }
    }
    SettingsRow {
        info: "Remet les boutons du dock dans leur ordre d'origine."
        last: true
        name: "Disposition par défaut"
        icon: "refresh"
        ReglagesBouton { label: "Rétablir"; onClicked: grp.reset() }
    }
}
