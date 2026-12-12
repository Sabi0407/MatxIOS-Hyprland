pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import "../Singletons"

/**
 * Page « Notifications » de la fenêtre Réglages : durée d'affichage des toasts, Ne pas déranger (manuel et programmé,
 * avec le droit de passage des notifications urgentes), masquage du contenu, et un interrupteur par application vue
 * (« muet » = pas de toast, la notification reste dans le centre). Les durées et le NPD programmé sont appliqués par
 * Singletons/Notifs.qml.
 */
Column {
    id: page

    property string tab: ""

    width: parent ? parent.width : 0
    spacing: Ui.pageGap

    /** Applis qui ont déjà notifié (historique) ou qu'on a mises en sourdine. */
    readonly property var apps: {
        var seen = {};
        var h = Notifs.history || [];
        for (var i = 0; i < h.length; i++)
            if (h[i] && h[i].app) seen[h[i].app] = true;
        var m = Notifs.mutedApps || {};
        for (var k in m) seen[k] = true;
        return Object.keys(seen).sort(function (a, b) { return a.toLowerCase().localeCompare(b.toLowerCase()); });
    }
    /** Heures proposées pour la plage de Ne pas déranger : toutes les 30 minutes. */
    readonly property var times: {
        var o = [];
        for (var m = 0; m < 24 * 60; m += 30) {
            var hh = Math.floor(m / 60), mm = m % 60;
            var s = (hh < 10 ? "0" : "") + hh + ":" + (mm < 10 ? "0" : "") + mm;
            o.push({ label: s, value: s });
        }
        return o;
    }

    ReglagesGroupe {
        title: "Affichage"
        SettingsRow {
            name: "Durée d'affichage"
            status: Flags.notifSec + " secondes"
            icon: "clock"
            SettingsSeg {
                plain: true
                options: [{ label: "3 s", value: 3 }, { label: "5 s", value: 5 }, { label: "8 s", value: 8 }, { label: "12 s", value: 12 }]
                value: Flags.notifSec
                onPicked: (v) => Flags.notifSec = v
            }
        }
        SettingsRow {
            name: "Masquer le contenu"
            info: "Les toasts n'affichent plus le texte des messages (seulement l'appli). Aussi actif automatiquement pendant un partage d'écran."
            icon: "eye-slash"
            last: true
            LinkToggle { on: Flags.notifPrivate; onToggled: Flags.notifPrivate = !Flags.notifPrivate }
        }
    }

    ReglagesGroupe {
        title: "Tri automatique"
        note: "Ces réglages ne suppriment rien : tout reste dans le journal."
        SettingsRow {
            name: "Lecture à l'ouverture"
            info: "Ouvrir une appli efface ses notifications du centre (sa fenêtre doit rester au premier plan ~1 s). Les alertes critiques restent jusqu'à fermeture."
            icon: "eye"
            LinkToggle { on: Flags.notifAutoRead; onToggled: Flags.notifAutoRead = !Flags.notifAutoRead }
        }
        SettingsRow {
            name: "Priorité automatique"
            icon: "sparkles"
            LinkToggle { on: Flags.notifSmart; onToggled: Flags.notifSmart = !Flags.notifSmart }
        }
        SettingsRow {
            name: "Applis repliées"
            info: "Une ligne par appli : nom, nombre de notifications et dernier message. Un clic sur la ligne déplie la liste."
            icon: "layers"
            LinkToggle { on: Flags.notifFoldGroups; onToggled: Flags.notifFoldGroups = !Flags.notifFoldGroups }
        }
        SettingsRow {
            name: "Fusion des doublons"
            info: "Un même incident signalé par Uptime Kuma, Gotify et Proxmox ne laisse qu'une notification, avec un compteur."
            icon: "layers"
            last: true
            LinkToggle { on: Flags.notifDedup; onToggled: Flags.notifDedup = !Flags.notifDedup }
        }
    }

    /** Journal : tout ce qui est arrivé, même effacé du centre ou lu automatiquement (déplacé ici depuis la surface de l'île). */
    property bool journalClearArmed: false
    Timer { id: journalDisarm; interval: 4000; onTriggered: page.journalClearArmed = false }
    ReglagesGroupe {
        title: "Journal"
        folded: true
        note: "Tout ce qui est arrivé, même effacé du centre ou lu automatiquement. Ne se vide pas tout seul avant la fin de la durée choisie."

        SettingsRow {
            name: "Durée du journal"
            status: Flags.notifJournalDays + " jours"
            icon: "clock"
            SettingsSeg {
                plain: true
                options: [{ label: "3 j", value: 3 }, { label: "7 j", value: 7 }, { label: "14 j", value: 14 }, { label: "30 j", value: 30 }]
                value: Flags.notifJournalDays
                onPicked: (v) => Flags.notifJournalDays = v
            }
        }
        Item {
            width: parent.width
            height: journalView.implicitHeight + 14
            NotifJournal {
                id: journalView
                x: 8
                y: 4
                width: parent.width - 16
                s: 1
                maxHeight: 440
            }
        }
        SettingsRow {
            name: "Vider le journal"
            status: Notifs.journal.length + " notification" + (Notifs.journal.length > 1 ? "s" : "")
            icon: "trash"
            last: true
            ReglagesBouton {
                label: page.journalClearArmed ? "Confirmer" : "Vider"
                enabled: Notifs.journal.length > 0
                onClicked: {
                    if (!page.journalClearArmed) { page.journalClearArmed = true; journalDisarm.restart(); return; }
                    page.journalClearArmed = false;
                    Notifs.clearJournal();
                }
            }
        }
    }

    ReglagesGroupe {
        title: "Ne pas déranger"
        note: "Pendant Ne pas déranger, les notifications n'apparaissent pas sous l'île ; elles restent dans le centre."
        SettingsRow {
            name: "Ne pas déranger"
            icon: "dnd"
            LinkToggle { on: Flags.dnd; onToggled: Flags.dnd = !Flags.dnd }
        }
        SettingsRow {
            name: "Couper aussi le son"
            icon: "speaker"
            LinkToggle { on: Flags.dndMute; onToggled: Flags.dndMute = !Flags.dndMute }
        }
        SettingsRow {
            name: "Programmer"
            status: Flags.dndSched ? ("Chaque jour de " + Flags.dndFrom + " à " + Flags.dndTo) : "Aucune programmation"
            icon: "calendar"
            LinkToggle { on: Flags.dndSched; onToggled: Flags.dndSched = !Flags.dndSched }
        }
        SettingsRow {
            visible: Flags.dndSched
            name: "De"
            icon: "moon"
            ReglagesSelect { options: page.times; value: Flags.dndFrom; onPicked: (v) => Flags.dndFrom = v }
        }
        SettingsRow {
            visible: Flags.dndSched
            name: "À"
            icon: "sun"
            ReglagesSelect { options: page.times; value: Flags.dndTo; onPicked: (v) => Flags.dndTo = v }
        }
        SettingsRow {
            name: "Laisser passer les urgentes"
            info: "Une notification marquée « critique » par l'appli (batterie très faible, alerte système…) s'affiche même pendant Ne pas déranger."
            icon: "alert"
            last: true
            LinkToggle { on: Flags.notifCritical; onToggled: Flags.notifCritical = !Flags.notifCritical }
        }
    }

    ReglagesGroupe {
        title: "Applications"
        note: page.apps.length > 0
            ? "Une règle par appli : prioritaire (en haut du centre), sans aperçu du contenu, ou muet (pas de toast, tout reste dans le centre)."
            : "Les applis apparaissent ici après leur première notification."
        Repeater {
            model: page.apps
            delegate: SettingsRow {
                id: appRow
                required property string modelData
                required property int index
                name: appRow.modelData
                icon: Notifs.appRule(appRow.modelData) === "mute" ? "speaker-off" : "bell"
                last: appRow.index === page.apps.length - 1
                ReglagesSelect {
                    options: [{ label: "Normale", value: "" }, { label: "Prioritaire", value: "high" }, { label: "Sans aperçu", value: "private" }, { label: "Muette", value: "mute" }]
                    value: Notifs.appRule(appRow.modelData)
                    onPicked: (v) => Notifs.setAppRule(appRow.modelData, v)
                }
            }
        }
    }

    ReglagesGroupe {
        adv: true
        title: "Essai"
        SettingsRow {
            name: "Envoyer une notification de test"
            icon: "bell"
            last: true
            ReglagesBouton {
                label: "Tester"
                icon: "bell"
                onClicked: Quickshell.execDetached(["notify-send", "-a", "Réglages", "Test des notifications",
                    "Durée d'affichage : " + Flags.notifSec + " s."])
            }
        }
    }
}
