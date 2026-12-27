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
    /** Conversations coupées en ce moment (clés « appli<US>conversation »). */
    readonly property var convs: Object.keys(Notifs.mutedConvs).filter(function (k) { return Notifs.isConvMuted(k); }).sort()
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
        shown: page.tab === "" || page.tab === "general"
        title: "Affichage"
        SettingsRow {
            info: "Temps pendant lequel une notification reste affichée."
            name: "Durée d'affichage"
            status: Flags.notifSec + " secondes"
            icon: "clock"
            ReglagesSelect {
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
        shown: page.tab === "tri"
        title: "Tri automatique"
        note: "Ces réglages ne suppriment rien."
        SettingsRow {
            name: "Lecture à l'ouverture"
            info: "Ouvrir une appli efface ses notifications du centre (sa fenêtre doit rester au premier plan ~1 s). Les alertes critiques restent jusqu'à fermeture."
            icon: "eye"
            LinkToggle { on: Flags.notifAutoRead; onToggled: Flags.notifAutoRead = !Flags.notifAutoRead }
        }
        SettingsRow {
            info: "Range les notifications par importance."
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

    ReglagesGroupe {
        shown: page.tab === "" || page.tab === "general"
        title: "Ne pas déranger"
        note: "Pendant Ne pas déranger, les notifications n'apparaissent pas sous l'île ; elles restent dans le centre."
        SettingsRow {
            info: "Les notifications ne s'affichent plus ; tu les retrouves dans le centre de notifications."
            name: "Ne pas déranger"
            icon: "dnd"
            LinkToggle { on: Flags.dnd; onToggled: Flags.dnd = !Flags.dnd }
        }
        SettingsRow {
            info: "En Ne pas déranger, les sons de notification sont coupés aussi."
            name: "Couper aussi le son"
            icon: "speaker"
            LinkToggle { on: Flags.dndMute; onToggled: Flags.dndMute = !Flags.dndMute }
        }
        SettingsRow {
            info: "Active Ne pas déranger tout seul entre les heures choisies."
            name: "Programmer"
            status: Flags.dndSched ? ("Chaque jour de " + Flags.dndFrom + " à " + Flags.dndTo) : "Aucune programmation"
            icon: "calendar"
            LinkToggle { on: Flags.dndSched; onToggled: Flags.dndSched = !Flags.dndSched }
        }
        SettingsRow {
            info: "Heure de début."
            visible: Flags.dndSched
            name: "De"
            icon: "moon"
            ReglagesSelect { options: page.times; value: Flags.dndFrom; onPicked: (v) => Flags.dndFrom = v }
        }
        SettingsRow {
            info: "Heure de fin."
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
        shown: page.tab === "applis"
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
        shown: page.tab === "applis" && page.convs.length > 0
        title: "Conversations coupées"
        note: "Ni bulle ni son ; les messages restent dans le centre. Un appel entrant s'affiche toujours."
        Repeater {
            model: page.convs
            delegate: SettingsRow {
                id: convRow
                required property string modelData
                required property int index
                name: Notifs.hideContent ? "Conversation" : modelData.split("\u001f")[1]
                status: modelData.split("\u001f")[0] + ", " + Notifs.muteLabel(modelData)
                icon: "speaker-off"
                last: index === page.convs.length - 1
                ReglagesBouton { label: "Rétablir"; onClicked: Notifs.setConvMute(convRow.modelData, -1) }
            }
        }
    }
}
