pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Io
import "../Singletons"

/**
 * Page « Énergie » de la fenêtre Réglages.
 *  - Profil : économie / équilibré / performance (Energy.qml : processeur et
 *    luminosité).
 *  (Délais de verrouillage et de veille : page Verrouillage › Inactivité.)
 *  - Batterie : charge, temps restant, consommation, santé, limite de charge.
 */
Column {
    id: page

    property string tab: "profil"

    width: parent ? parent.width : 0
    spacing: Ui.pageGap

    readonly property string helper: Quickshell.env("HOME") + "/.config/Scripts/quickshell/hypridle-set.py"
    property var idle: ({})

    Process {
        id: idleGet
        running: true
        command: ["python3", page.helper, "get"]
        stdout: StdioCollector {
            onStreamFinished: { try { page.idle = JSON.parse(this.text); } catch (e) {} }
        }
    }
    Process {
        id: idleSet
        onExited: idleGet.running = true
    }
    function setIdle(kind, secs) {
        if (idleSet.running) return;
        var o = Object.assign({}, page.idle);
        o[kind] = secs;
        page.idle = o;
        idleSet.command = ["python3", page.helper, "set", kind, String(secs)];
        idleSet.running = true;
    }
    function mins(s) { return s >= 3600 ? (s / 3600) + " h" : Math.round(s / 60) + " min"; }

    // ═══ PROFIL ════════════════════════════════════════════════════════
    ReglagesGroupe {
        visible: page.tab === "profil"
        title: "Profil d'énergie"

        SettingsRow {
            info: "Économie, Équilibré ou Performance : le PC privilégie la batterie ou la puissance."
            name: "Profil"
            status: Energy.label
            icon: Energy.glyph
            last: true
            SettingsSeg {
plain: true
                options: [{ label: "Économie", value: "power-saver" }, { label: "Équilibré", value: "balanced" }, { label: "Performance", value: "performance" }]
                value: Energy.profile
                onPicked: (v) => Energy.set(v)
            }
        }
    }

    ReglagesGroupe {
        visible: page.tab === "profil"
        title: "Session"

        SettingsRow {
            name: "PC actif depuis " + Uptime.text
            status: "Allumé " + Uptime.since
            icon: "clock"
            ReglagesTitre {
                text: Uptime.text
            }
        }
        SettingsRow {
            name: "Mode veille : ne pas verrouiller"
            info: "Activé : ni verrouillage ni veille automatiques (transfert long, présentation…)."
            icon: "awake"
            LinkToggle {
                on: Flags.keepAwake
                onToggled: Flags.keepAwake = !Flags.keepAwake
            }
        }
    }

    // ═══ BATTERIE ══════════════════════════════════════════════════════
    signal navigate(string id)
    ReglagesGroupe {
        visible: page.tab === "profil"
        title: "Veille et verrouillage"

        SettingsRow {
            info: "Délais d'extinction de l'écran, de verrouillage et de veille (Verrouillage › Inactivité)."
            name: "Délais d'inactivité"
            icon: "clock"
            last: true
            ReglagesBouton {
                label: "Configurer"
                icon: "cog"
                onClicked: page.navigate("verrouillage/inactivite")
            }
        }
    }

    ReglagesGroupe {
        visible: page.tab === "batterie"
        title: "Batterie"

        SettingsRow {
            visible: Battery.present
            name: Battery.pct + " %" + (Battery.charging ? " · en charge" : Battery.full ? " · pleine" : "")
            status: (Battery.hasTime ? Battery.timeStr + (Battery.charging ? " avant la charge complète" : " restantes") : "")
                + (Battery.rateW > 0 ? (Battery.hasTime ? " · " : "") + Battery.rateW.toFixed(1).replace(".", ",") + " W" : "")
            icon: Battery.charging ? "battery-charging" : Battery.low ? "battery-low" : "battery-full"
        }
        SettingsRow {
            visible: Battery.present && Battery.designSupported
            name: "Santé"
            status: Math.round(Battery.capacityWh) + " Wh sur " + Math.round(Battery.energyFullDesign) + " Wh d'origine"
            icon: "gauge"
            last: !ChargeLimit.supported
            ReglagesTitre {
                text: Math.round(100 * Battery.capacityWh / Math.max(1, Battery.energyFullDesign)) + " %"
            }
        }
        SettingsRow {
            info: "Arrête la charge à ce pourcentage pour ménager la batterie."
            visible: ChargeLimit.supported
            name: "Limite de charge"
            status: ChargeLimit.error.length ? ChargeLimit.error : "Charger moins haut ménage la batterie quand le PC reste branché"
            icon: "leaf"
            last: true
            SettingsSeg {
plain: true
                options: ChargeLimit.choices.map(function (c) { return { label: c + " %", value: c }; })
                value: ChargeLimit.value
                onPicked: (v) => ChargeLimit.set(v)
            }
        }
    }

    ReglagesGroupe {
        adv: true
        visible: page.tab === "profil"
        title: "Bouton d'alimentation"

        SettingsRow {
            info: "Ce que fait le bouton d'alimentation selon le nombre d'appuis."
            name: "Actions du bouton"
            icon: "shutdown"
            last: true
            ReglagesBouton {
                label: "Configurer"
                icon: "cog"
                onClicked: page.navigate("raccourcis/multi")
            }
        }
    }
}
