pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Widgets
import "../Singletons"

/**
 * Page « Verrouillage » de la fenêtre Réglages.
 *  - Écran verrouillé : disposition, police, secondes, image de fond, test du verrouillage, photo de profil.
 *  - Inactivité : délais de hypridle.conf (clavier, verrouillage, écran
 *    éteint, veille sur batterie / secteur) via hypridle-set.py.
 */
Column {
    id: page

    signal navigate(string id)

    property string tab: "ecran"

    width: parent ? parent.width : 0
    spacing: Ui.pageGap

    readonly property string home: Quickshell.env("HOME")
    readonly property string idleHelper: page.home + "/.config/Scripts/quickshell/hypridle-set.py"

    // ── Aperçu en direct : le vrai écran de verrouillage (lock/LockSurface.qml), réduit, avec les vraies données ──
    property string wallFile: ""
    readonly property bool wallIsImage: /\.(png|jpe?g|webp|bmp)$/i.test(page.wallFile)
    // Fond d'écran ACTUEL de l'île (et non l'ancien dernier_wallpaper.txt) ; une vidéo est remplacée par son image fixe.
    FileView {
        path: page.home + "/.local/state/dynamique-island-wallpaper"
        watchChanges: true
        onFileChanged: reload()
        onLoaded: {
            var t = text().trim();
            page.wallFile = /\.(png|jpe?g|webp|bmp)$/i.test(t) || t.length === 0 ? t : page.home + "/.local/state/dynamique-island-wallpaper-still.png";
        }
    }
    property bool previewOn: true
    function replay() { page.previewOn = false; replayT.restart(); }
    Timer { id: replayT; interval: 120; onTriggered: page.previewOn = true }
    // Style (Material / verre liquide) changé : l'aperçu repart pour prendre le nouveau.
    Connections { target: Flags; function onUiStyleChanged() { styleT.restart(); } }
    Timer { id: styleT; interval: 900; onTriggered: page.replay() }

    // ── Réglages simples de l'écran (lock-options.py) : « opt » = enregistré, « pv » = valeurs en cours de glissement
    readonly property string optHelper: page.home + "/.config/Scripts/quickshell/lock-options.py"
    property var opt: ({})
    property var pv: ({})
    readonly property var view: Object.assign({}, page.opt, page.pv)
    property var queue: []
    Process {
        id: optGet
        running: true
        command: ["python3", page.optHelper, "get"]
        stdout: StdioCollector { onStreamFinished: { try { page.opt = JSON.parse(this.text); } catch (e) {} } }
    }
    Process {
        id: optSet
        stdout: StdioCollector { onStreamFinished: { try { page.opt = JSON.parse(this.text); } catch (e) {} } }
        onExited: page.flush()
    }
    function flush() {
        if (optSet.running || page.queue.length === 0) return;
        var q = page.queue.slice(), c = q.shift();
        page.queue = q;
        optSet.command = c;
        optSet.running = true;
    }
    function setOpt(key, v) {
        var o = Object.assign({}, page.opt), p = Object.assign({}, page.pv);
        o[key] = v;
        delete p[key];
        page.opt = o;
        page.pv = p;
        var s = typeof v === "boolean" ? (v ? "1" : "0") : String(v);
        page.queue = page.queue.concat([["python3", page.optHelper, "set", key, s]]);
        page.flush();
    }
    function bval(key) { return page.view[key] === undefined ? true : !!page.view[key]; }

    // ── hypridle ──
    property var idle: ({})
    Process {
        id: idleGet
        running: true
        command: ["python3", page.idleHelper, "get"]
        stdout: StdioCollector { onStreamFinished: { try { page.idle = JSON.parse(this.text); } catch (e) {} } }
    }
    Process {
        id: idleSet
        onExited: idleGet.running = true
    }
    function setIdle(kind, secs) {
        if (idleSet.running) return;
        idleSet.command = ["python3", page.idleHelper, "set", kind, String(secs)];
        idleSet.running = true;
    }
    function dur(s) { return s >= 3600 ? (s / 3600) + " h" : s >= 60 ? Math.round(s / 60) + " min" : s + " s"; }

    // ═══ ÉCRAN VERROUILLÉ ══════════════════════════════════════════════
    ReglagesGroupe {
        visible: page.tab === "ecran"
        title: "Aperçu en direct"

        Item {
            id: previewBox
            width: parent.width
            height: previewCard.height + 6
            readonly property real cardW: Math.min(width - 8, 640)
            ClippingRectangle {
                id: previewCard
                anchors.horizontalCenter: parent.horizontalCenter
                y: 3
                width: previewBox.cardW
                height: Math.round(width * 9 / 16)
                radius: Ui.material ? 18 : 14
                color: Ui.material ? Qt.darker(Ui.setCard, 1.4) : "#000000"
                border.width: 1
                border.color: Qt.alpha(Theme.cream, 0.14)
                Loader {
                    id: previewLoader
                    anchors.fill: parent
                    active: page.tab === "ecran" && page.previewOn
                    // Chemin absolu : Quickshell refuse de résoudre un chemin relatif qui sort du dossier de l'île.
                    source: "file://" + page.home + "/.config/quickshell/lock/LockPreview.qml"
                    onLoaded: {
                        item.width = Qt.binding(function () { return previewCard.width; });
                        item.wallSource = Qt.binding(function () { return page.wallIsImage ? "file://" + page.wallFile : ""; });
                    }
                }
                ReglagesNote {
                    anchors.centerIn: parent
                    visible: previewLoader.status === Loader.Error
                    text: "Aperçu indisponible"
                }
            }
        }
    }

    Row {
        visible: page.tab === "ecran"
        anchors.horizontalCenter: parent.horizontalCenter
        spacing: 8
        ReglagesBouton {
            label: "Tester le verrouillage"
            icon: "lock"
            primary: true
            onClicked: Quickshell.execDetached([page.home + "/.config/Scripts/system/verrouillage/lock-start.sh"])
        }
        ReglagesBouton {
            label: "Rejouer l'aperçu"
            icon: "refresh"
            onClicked: page.replay()
        }
        ReglagesBouton {
            label: "Changer la photo"
            icon: "camera"
            onClicked: page.navigate("@photo")
        }
    }

    ReglagesGroupe {
        visible: page.tab === "ecran"
        title: "Écran de verrouillage"
        note: "L'écran Quickshell suit le style de l'île (Material ou verre liquide)."

        SettingsRow {
            name: "Disposition"
            info: "Complet : barre d'état, horloge, carte de connexion et média (v1). Minimal : une grosse horloge en verre et la pilule de l'île, où se tape le mot de passe (v2). Encoche : rien d'autre que l'île, qui affiche l'heure puis les points du mot de passe, et suit la face de l'île choisie (v3)"
            icon: "image"
            LockLayoutTiles {
                value: page.view.layout || "pilule"
                onPicked: (v) => { page.setOpt("layout", v); styleT.restart(); }
            }
        }
        SettingsRow {
            name: "Aperçu plein écran"
            info: "Montre l'écran de verrouillage tel qu'il sera (disposition, style, police, fond), sans verrouiller. Clic, Échap ou 12 s pour fermer."
            icon: "image"
            CardButton { label: "Aperçu"; primary: true; onClicked: Preview.openLock() }
        }
        SettingsRow {
            last: true
            name: "Police de l'horloge"
            info: "Automatique : SF Compact Rounded si installée (Minimal et verre liquide) ; en Material, Complet prend la police Android (Roboto Flex). Les autres choix s'appliquent aux trois dispositions."
            icon: "type"
            ReglagesSelect {
                options: [{ label: "Automatique", value: "auto" }, { label: "SF Compact Rounded", value: "sf" }, { label: "Roboto Flex (Android)", value: "roboto" },
                          { label: "Inter Display", value: "inter" }, { label: "Police de l'île", value: "ile" }]
                value: page.view.font || "auto"
                onPicked: (v) => { page.setOpt("font", v); styleT.restart(); }
            }
        }
    }

    ReglagesGroupe {
        visible: page.tab === "ecran" && page.view.layout === "encoche"
        title: "Encoche"
        note: "Chaque ajout reste dans l'encoche, rien d'autre n'apparaît à l'écran. Appliqué au prochain verrouillage ; l'aperçu se recharge tout seul."

        SettingsRow {
            name: "Date"
            info: "La date courte (par exemple « ven. 20 ») à côté de l'heure"
            icon: "calendar"
            LinkToggle { on: page.bval("notch_date"); onToggled: { page.setOpt("notch_date", !page.bval("notch_date")); styleT.restart(); } }
        }
        SettingsRow {
            name: "Batterie"
            info: "Le pourcentage seulement quand la batterie charge ou passe sous 20 % (orange, rouge sous 10 %) ; sinon rien"
            icon: "battery"
            LinkToggle { on: page.bval("notch_battery"); onToggled: { page.setOpt("notch_battery", !page.bval("notch_battery")); styleT.restart(); } }
        }
        SettingsRow {
            name: "Barre de vérification"
            info: "Une fine barre glisse sous les points pendant que le mot de passe est vérifié"
            icon: "refresh"
            LinkToggle { on: page.bval("notch_progress"); onToggled: { page.setOpt("notch_progress", !page.bval("notch_progress")); styleT.restart(); } }
        }
        SettingsRow {
            name: "Compteur d'essais"
            info: "Après trois refus, l'encoche indique le nombre d'essais (« Incorrect, 3 essais »)"
            icon: "alert"
            LinkToggle { on: page.bval("notch_tries"); onToggled: { page.setOpt("notch_tries", !page.bval("notch_tries")); styleT.restart(); } }
        }
        SettingsRow {
            name: "Aperçu du dernier caractère"
            info: "Le dernier caractère tapé reste visible une demi-seconde avant de devenir un point. Désactivé par défaut : quelqu'un qui regarde l'écran peut le lire"
            icon: "eye"
            LinkToggle { on: page.view.notch_peek === true; onToggled: { page.setOpt("notch_peek", !(page.view.notch_peek === true)); styleT.restart(); } }
        }
        SettingsRow {
            name: "Reflet à l'arrivée"
            info: "Un reflet traverse l'encoche une fois quand l'écran se verrouille (verre liquide seulement, sans effet en Material)"
            icon: "sparkles"
            last: true
            LinkToggle { on: page.bval("notch_shine"); onToggled: { page.setOpt("notch_shine", !page.bval("notch_shine")); styleT.restart(); } }
        }
    }

    ReglagesGroupe {
        visible: page.tab === "ecran"
        title: "Fond"
        note: "Appliqué au prochain verrouillage."

        SettingsRow {
            info: "Image affichée derrière l'écran verrouillé."
            name: "Image de fond"
            icon: "image"
            last: true
            SettingsSeg {
                plain: true
                options: [{ label: "Capture floutée", value: "screenshot" }, { label: "Fond d'écran", value: "wallpaper" }]
                value: page.view.bg
                onPicked: (v) => page.setOpt("bg", v)
            }
        }
    }

    ReglagesGroupe {
        visible: page.tab === "ecran"
        title: "Sécurité"

        SettingsRow {
            info: "Ouvre Verrouillage › Confidentialité."
            name: "Caméra, YubiKey"
            icon: "camera"
            last: true
            ReglagesBouton {
                label: "Ouvrir"
                icon: "shield"
                onClicked: page.navigate("confidentialite")
            }
        }
    }

    // ═══ INACTIVITÉ ════════════════════════════════════════════════════
    ReglagesGroupe {
        visible: page.tab === "inactivite"
        title: "Quand tu t'absentes"

        SettingsRow {
            info: "Éteint le rétroéclairage du clavier après ce temps sans activité."
            name: "Éteindre le clavier rétroéclairé"
            icon: "keyboard"
            ReglagesSelect{
                options: [{ label: "5 s", value: 5 }, { label: "10 s", value: 10 }, { label: "30 s", value: 30 }, { label: "1 min", value: 60 }]
                value: page.idle.kbd
                onPicked: (v) => page.setIdle("kbd", v)
            }
        }
        SettingsRow {
            info: "Verrouille la session après ce temps sans activité."
            name: "Verrouiller"
            icon: "lock"
            ReglagesSelect{
                options: [{ label: "3 min", value: 180 }, { label: "5 min", value: 300 }, { label: "10 min", value: 600 }, { label: "15 min", value: 900 }]
                value: page.idle.lock
                onPicked: (v) => page.setIdle("lock", v)
            }
        }
        SettingsRow {
            info: "Éteint l'écran après ce temps sans activité."
            name: "Éteindre l'écran"
            status: page.idle.dpms ? "Après le verrouillage (au total : " + page.dur(page.idle.dpms) + ")" : ""
            icon: "monitor"
            ReglagesSelect{
                options: [{ label: "15 s", value: 15 }, { label: "30 s", value: 30 }, { label: "1 min", value: 60 }, { label: "2 min", value: 120 }]
                value: page.idle.dpms - page.idle.lock
                onPicked: (v) => page.setIdle("dpms_after", v)
            }
        }
        SettingsRow {
            name: "Veille automatique du PC (suspension)"
            info: "Coupée : le PC ne se met jamais en veille seul, quels que soient les délais ci-dessous. Un transfert en cours n'est jamais coupé."
            icon: "suspend"
            LinkToggle {
                on: SleepAuto.enabled
                onToggled: SleepAuto.set(!SleepAuto.enabled)
            }
        }
        SettingsRow {
            info: "Met le PC en veille après ce temps sans activité, sur batterie."
            name: "Veille sur batterie"
            icon: "battery"
            ReglagesSelect{
                options: [{ label: "10 min", value: 600 }, { label: "15 min", value: 900 }, { label: "30 min", value: 1800 }, { label: "1 h", value: 3600 }]
                value: page.idle.battery
                onPicked: (v) => page.setIdle("battery", v)
            }
        }
        SettingsRow {
            info: "Met le PC en veille après ce temps sans activité, sur secteur."
            name: "Veille sur secteur"
            icon: "bolt"
            last: true
            ReglagesSelect{
                options: [{ label: "30 min", value: 1800 }, { label: "1 h", value: 3600 }, { label: "2 h", value: 7200 }, { label: "4 h", value: 14400 }]
                value: page.idle.ac
                onPicked: (v) => page.setIdle("ac", v)
            }
        }
    }
}
