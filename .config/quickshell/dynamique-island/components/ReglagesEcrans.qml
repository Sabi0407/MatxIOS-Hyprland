pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Io
import "../Singletons"

/**
 * Page « Écrans » de la fenêtre Réglages.
 *  - Écrans : écrans branchés, bascule étendu / interne / externe
 *    (gestion-capot-ecrans.sh, comme la page Capot de l'île).
 *  - Capot : ce qui se passe à la fermeture / l'ouverture (lid.conf, écrit par
 *    « gestion-capot-ecrans.sh config set », relu en direct).
 *  - Filtre de nuit : hyprsunset via NightLight.qml.
 */
Column {
    id: page

    property string tab: "ecrans"

    width: parent ? parent.width : 0
    spacing: Ui.pageGap

    readonly property string script: Quickshell.env("HOME") + "/.config/Scripts/hypr/gestion-capot-ecrans.sh"

    // ═══ PRÉSENTATION (ex-page Profils : les profils sont maintenant une tuile de la carte Wi-Fi) ═══
    ReglagesGroupe {
        visible: page.tab === "presentation"
        title: "Mode présentation"
        note: "Masque les notifications et l'aperçu des fenêtres pendant un partage d'écran."

        SettingsRow {
            info: "Le mode présentation s'active tout seul quand tu partages ton écran."
            flag: "presentationAuto"
            name: "Au partage d'écran"
            icon: "monitor"
            LinkToggle {
                on: Flags.presentationAuto
                onToggled: Flags.presentationAuto = !Flags.presentationAuto
            }
        }
        SettingsRow {
            name: Presentation.on ? "Présentation en cours" : "Présenter maintenant"
            icon: "eye-off"
            last: true
            ReglagesBouton {
                label: Presentation.on ? "Terminer" : "Commencer"
                primary: !Presentation.on
                onClicked: Presentation.toggle()
            }
        }
    }

    // ── lid.conf : CLÉ=valeur, relu à chaque changement ──
    property var lid: ({})
    FileView {
        id: lidFile
        path: Quickshell.env("HOME") + "/.config/hypr/lid.conf"
        watchChanges: true
        printErrors: false
        onFileChanged: reload()
        onLoaded: {
            var o = {};
            var l = text().split("\n");
            for (var i = 0; i < l.length; i++) {
                var m = l[i].match(/^\s*([A-Z_]+)=("?)([^"#]*)\2/);
                if (m) o[m[1]] = m[3].trim();
            }
            page.lid = o;
        }
    }
    function lidSet(key, value) {
        Quickshell.execDetached([page.script, "config", "set", key, String(value)]);
    }
    /** Applique un mode tout de suite (même commande que la page Capot). */
    function apply(key, value, action) {
        Quickshell.execDetached(["bash", "-c",
            "'" + page.script + "' config set " + key + " " + value + " && "
            + "CAPOT_LOCK_WAIT_SECS=15 LOCK_SANS_EXTERNE=0 SUSPEND_SANS_EXTERNE=0 '" + page.script + "' " + action]);
    }

    // Écrans connus d'Hyprland (allumés ou non), relus toutes les 3 s.
    property var monitors: []
    readonly property bool hasExternal: page.monitors.some(function (m) { return m.name !== "eDP-1"; })
    Process {
        id: monProbe
        command: ["hyprctl", "monitors", "all", "-j"]
        stdout: StdioCollector {
            onStreamFinished: { try { page.monitors = JSON.parse(this.text); } catch (e) {} }
        }
    }
    Timer {
        interval: 3000
        repeat: true
        running: page.tab === "ecrans"
        triggeredOnStart: true
        onTriggered: if (!monProbe.running) monProbe.running = true
    }

    function hhmm(min) { return ("0" + Math.floor(min / 60)).slice(-2) + ":" + ("0" + (min % 60)).slice(-2); }

    // ═══ ÉCRANS ════════════════════════════════════════════════════════
    ReglagesGroupe {
        visible: page.tab === "ecrans"
        title: "Écrans branchés"

        Repeater {
            model: page.monitors
            delegate: SettingsRow {
                id: mon
                required property var modelData
                required property int index
                readonly property var o: mon.modelData
                name: mon.o.name === "eDP-1" ? "Écran du portable" : (mon.o.description || "Écran externe") + " (" + mon.o.name + ")"
                status: mon.o.disabled ? "Éteint"
                    : mon.o.width + "×" + mon.o.height + " · " + Math.round(mon.o.refreshRate) + " Hz · échelle " + mon.o.scale
                      + " · position " + mon.o.x + "×" + mon.o.y
                icon: mon.o.name === "eDP-1" ? "computer" : "monitor"
                last: mon.index === page.monitors.length - 1
            }
        }
    }

    ReglagesGroupe {
        visible: page.tab === "ecrans"
        title: "Disposition"
        note: page.hasExternal ? "Super+R remet le mode étendu à tout moment." : "Branche un écran externe pour choisir une disposition."

        SettingsRow {
            info: "Comment utiliser deux écrans : étendu, dupliqué, externe seul ou portable seul."
            name: "Mode d'affichage"
            icon: "app-window"
            last: true
            Row {
                spacing: 6
                enabled: page.hasExternal
                opacity: enabled ? 1 : 0.4
                ReglagesBouton { label: "Étendu"; onClicked: page.apply("LID_OPEN_MODE", "etendu", "forcer-ouvrir") }
                ReglagesBouton { label: "Portable seul"; onClicked: page.apply("LID_OPEN_MODE", "interne-seul", "forcer-ouvrir") }
                ReglagesBouton { label: "Externe seul"; onClicked: page.apply("LID_CLOSE_MODE", "externe-seul", "forcer-fermer") }
            }
        }
    }

    // ═══ ANIMATIONS (les deux écrans) ══════════════════════════════════
    /** Rejoue l'animation 0,5 s après le choix d'un style (le temps que la sélection soit enregistrée). */
    Timer { id: replay; interval: 500; onTriggered: page.tryFx() }
    function tryFx() { Displays.fx("etendu", Displays.external ? (Displays.external.description || Displays.external.name) : ""); }

    ReglagesGroupe {
        visible: page.tab === "ecrans"
        title: "Animations de changement d'écran"

        SettingsRow {
            flag: "displayZoom"
            name: "Zoom et dézoom"
            info: "Les écrans rétrécissent puis reviennent plein cadre quand le HDMI est branché ou que le mode change."
            icon: "expand"
            LinkToggle { on: Flags.displayZoom; onToggled: Flags.displayZoom = !Flags.displayZoom }
        }
        SettingsRow {
            flag: "displayZoomStyle"
            name: "Style de l'animation"
            info: "Zoom : l'écran rétrécit puis revient. Apparition : il sort du noir en zoomant. Fondu : il passe par le noir. Glissement : il arrive de la droite. Allumage : une ligne s'ouvre."
            icon: "sparkles"
            enabled: Flags.displayZoom
            opacity: enabled ? 1 : 0.5
            ReglagesSelect {
                options: [{ label: "Zoom", value: "zoom" }, { label: "Apparition", value: "apparition" }, { label: "Fondu", value: "fondu" },
                          { label: "Glissement", value: "glisse" }, { label: "Allumage", value: "allumage" }]
                value: Flags.displayZoomStyle
                onPicked: (v) => { Flags.displayZoomStyle = v; replay.restart(); }
            }
        }
        SettingsRow {
            flag: "displaySpeed"
            name: "Vitesse"
            info: "Vitesse du zoom et de la carte de transition."
            icon: "gauge"
            SettingsSeg {
                plain: true
                options: [{ label: "Lent", value: "lent" }, { label: "Normal", value: "normal" }, { label: "Rapide", value: "rapide" }]
                value: Flags.displaySpeed
                onPicked: (v) => { Flags.displaySpeed = v; replay.restart(); }
            }
        }
        SettingsRow {
            flag: "displayFx"
            name: "Carte de transition"
            info: "Une carte animée au centre de chaque écran quand le mode change ou qu'un écran est branché ou débranché."
            icon: "monitor"
            LinkToggle { on: Flags.displayFx; onToggled: Flags.displayFx = !Flags.displayFx }
        }
        SettingsRow {
            name: "Essayer"
            status: "Rejoue l'animation maintenant"
            icon: "play"
            last: true
            ReglagesBouton { label: "Aperçu"; onClicked: page.tryFx() }
        }
    }

    // ═══ CAPOT ═════════════════════════════════════════════════════════
    ReglagesGroupe {
        visible: page.tab === "capot"
        title: "Avec un écran externe"

        SettingsRow {
            info: "Ce qui se passe quand tu fermes le capot avec un écran externe branché."
            name: "À la fermeture"
            icon: "chevron-down"
            SettingsSeg {
plain: true
                options: [{ label: "Externe seul", value: "externe-seul" }, { label: "Portable seul", value: "interne-seul" }]
                value: page.lid.LID_CLOSE_MODE || "externe-seul"
                onPicked: (v) => page.lidSet("LID_CLOSE_MODE", v)
            }
        }
        SettingsRow {
            info: "Ce qui se passe quand tu rouvres le capot avec un écran externe branché."
            name: "À l'ouverture"
            icon: "chevron-up"
            SettingsSeg {
plain: true
                options: [{ label: "Étendu", value: "etendu" }, { label: "Portable seul", value: "interne-seul" }]
                value: page.lid.LID_OPEN_MODE || "etendu"
                onPicked: (v) => page.lidSet("LID_OPEN_MODE", v)
            }
        }
        SettingsRow {
            info: "Le son passe par l'écran externe (HDMI) quand il est branché."
            name: "Son sur l'écran externe"
            icon: "speaker"
            last: true
            LinkToggle {
                on: page.lid.AUDIO_AUTO_SWITCH === "1"
                onToggled: page.lidSet("AUDIO_AUTO_SWITCH", page.lid.AUDIO_AUTO_SWITCH === "1" ? 0 : 1)
            }
        }
    }

    // ═══ FILTRE DE NUIT ════════════════════════════════════════════════
    ReglagesGroupe {
        visible: page.tab === "nuit"
        title: "Filtre de nuit"
        note: NightLight.available ? "Lumière plus chaude le soir (hyprsunset)." : ""

        SettingsRow {
            visible: !NightLight.available && !Cours.active
            name: "hyprsunset ne répond pas"
            icon: "moon"
            ReglagesBouton {
                label: "Réparer"
                icon: "refresh"
                primary: true
                busy: repair.running
                onClicked: repair.running = true
            }
            Process {
                id: repair
                command: ["sh", "-c", "systemctl --user reset-failed hyprsunset.service; systemctl --user restart hyprsunset.service; sleep 1"]
                onExited: NightLight.pushLive()
            }
        }

        SettingsRow {
            visible: Cours.active
            name: "Indisponible en mode cours"
            info: "Le filtre de nuit n'existe qu'en mode normal. Ses réglages et ses horaires sont conservés et reprennent à la sortie du mode cours."
            icon: "school"
            last: true
        }
        SettingsRow {
            info: "Quand le filtre de nuit s'allume."
            visible: !Cours.active
            name: "Mode"
            status: NightLight.warmNow ? "Actif en ce moment" : "Inactif en ce moment"
            icon: "moon"
            SettingsSeg {
plain: true
                options: [{ label: "Coupé", value: "off" }, { label: "Toujours", value: "on" }, { label: "Programmé", value: "scheduled" }]
                value: Flags.nightLightMode
                onPicked: (v) => NightLight.setMode(v)
            }
        }
        SettingsRow {
            info: "Chaleur de la lumière : plus bas, plus orangé."
            visible: !Cours.active
            name: "Température"
            status: Flags.nightLightTemp + " K (plus bas = plus chaud)"
            icon: "sun"
            last: Flags.nightLightMode !== "scheduled"
            ReglagesSlider {
                from: 2500; to: 6000; step: 100
                marks: [3000, 4000, 5000]
                format: function (v) { return Math.round(v) + " K"; }
                value: Flags.nightLightTemp
                onCommitted: (v) => NightLight.setTemp(Math.round(v))
            }
        }
        SettingsRow {
            info: "Heure où le filtre s'allume."
            visible: Flags.nightLightMode === "scheduled" && !Cours.active
            name: "Début"
            status: page.hhmm(Flags.nightLightOnMin)
            icon: "clock"
            ReglagesSelect{
                options: [{ label: "19:00", value: 1140 }, { label: "20:00", value: 1200 }, { label: "21:00", value: 1260 }, { label: "22:00", value: 1320 }]
                value: Flags.nightLightOnMin
                onPicked: (v) => NightLight.setOnMin(v)
            }
        }
        SettingsRow {
            info: "Heure où le filtre s'éteint."
            visible: Flags.nightLightMode === "scheduled" && !Cours.active
            name: "Fin"
            status: page.hhmm(Flags.nightLightOffMin)
            icon: "clock"
            last: true
            SettingsSeg {
plain: true
                options: [{ label: "06:00", value: 360 }, { label: "07:00", value: 420 }, { label: "08:00", value: 480 }]
                value: Flags.nightLightOffMin
                onPicked: (v) => NightLight.setOffMin(v)
            }
        }
    }

    ReglagesGroupe {
        adv: true
        visible: page.tab === "capot"
        title: "Sans écran externe"
        folded: true
        note: "Quand un transfert ou « Empêcher la veille » est actif, la mise en veille attend."

        SettingsRow {
            info: "Fermer le capot verrouille la session, quand aucun écran externe n'est branché."
            name: "Verrouiller à la fermeture"
            icon: "lock"
            LinkToggle {
                on: page.lid.LOCK_SANS_EXTERNE === "1"
                onToggled: page.lidSet("LOCK_SANS_EXTERNE", page.lid.LOCK_SANS_EXTERNE === "1" ? 0 : 1)
            }
        }
        SettingsRow {
            info: "Fermer le capot met le PC en veille, quand aucun écran externe n'est branché."
            name: "Mettre en veille à la fermeture"
            icon: "suspend"
            last: page.lid.SUSPEND_SANS_EXTERNE !== "1"
            LinkToggle {
                on: page.lid.SUSPEND_SANS_EXTERNE === "1"
                onToggled: page.lidSet("SUSPEND_SANS_EXTERNE", page.lid.SUSPEND_SANS_EXTERNE === "1" ? 0 : 1)
            }
        }
        SettingsRow {
            info: "Temps entre la fermeture du capot et la mise en veille."
            visible: page.lid.SUSPEND_SANS_EXTERNE === "1"
            name: "Délai avant la veille"
            icon: "stopwatch"
            last: true
            ReglagesSelect{
                options: [{ label: "2 s", value: "2" }, { label: "10 s", value: "10" }, { label: "30 s", value: "30" }, { label: "1 min", value: "60" }]
                value: page.lid.SUSPEND_DELAY_SECS || "2"
                onPicked: (v) => page.lidSet("SUSPEND_DELAY_SECS", v)
            }
        }
    }
}
