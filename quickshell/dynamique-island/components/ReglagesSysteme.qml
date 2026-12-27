pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import "../Singletons"
import "../lib/format.js" as Fmt

/**
 * Page « Arch Linux » de Réglages › Maintenance : pacman, AUR et Flatpak, avec la progression en direct et la liste
 * des paquets en attente (version actuelle → nouvelle). Les serveurs du homelab ont leur propre page
 * (Réglages › Homelab › MAJ serveurs) : rien d'eux ici. S'appuie sur les singletons de l'île (Updates, Flags).
 */
Column {
    id: page

    property string tab: "maj"

    width: parent ? parent.width : 0
    spacing: Ui.pageGap

    /** « à l'instant », « il y a 12 min », « il y a 3 h », « 03/10 18:02 ». */
    function ago(iso) { return Fmt.ago(iso); }
    function plural(n, one, many) { return n + " " + (n > 1 ? many : one); }
    /** Ouvre une page de l'île dans sa carte (liste détaillée). */
    function card(view) { IleBus.call("wifiCardView", ["", view]); }

    // Rafraîchit « il y a N min » pendant que la page est ouverte.
    property int tick: 0
    Timer { interval: 30000; running: true; repeat: true; onTriggered: page.tick++ }

    /** Paquets en attente, toutes sources confondues : { n: nom, o: version actuelle, v: nouvelle, src }. Les époques (« 1: ») sont retirées. */
    property bool allPkgs: false
    function ver(x) { return String(x || "").replace(/^\d+:/, ""); }
    readonly property var pkgs: Updates.repo.map(function (p) { return { n: p.name, o: page.ver(p.old), v: page.ver(p.new), src: "Système" }; })
        .concat(Updates.aur.map(function (p) { return { n: p.name, o: page.ver(p.old), v: page.ver(p.new), src: "AUR" }; }))
        .concat(Updates.flatpak.map(function (p) { return { n: p.name, o: page.ver(p.old), v: page.ver(p.new), src: "Flatpak" }; }))
    /** Paquets qui demandent un redémarrage ou dont la mise à jour mérite l'attention. */
    readonly property var sensibles: Updates.repo.filter(function (p) { return /^(linux|linux-lts|linux-firmware|systemd|glibc|openssl|mesa|nvidia|grub|mkinitcpio)(-[a-z-]*)?$/.test(p.name); })
        .map(function (p) { return p.name; })

    // ── MISES À JOUR : ARCH LINUX ──────────────────────────────────────
    ReglagesGroupe {
        title: "Arch Linux"
        note: "pacman, AUR et Flatpak, puis nettoyage (caches, orphelins, journaux)."

        SettingsRow {
            name: Updates.running ? "Mise à jour en cours"
                : Updates.checking ? "Recherche…"
                : !Updates.known ? "Pas encore vérifié"
                : Updates.count > 0 ? page.plural(Updates.count, "mise à jour disponible", "mises à jour disponibles")
                : "Système à jour"
            status: Updates.running ? (Updates.stepLabel + (Updates.line.length ? " · " + Updates.line : "") + (UpdateEta.pc.remain > 3 ? " · reste " + UpdateEta.fmt(UpdateEta.pc.remain) : ""))
                : (page.tick, "Dernière vérification : " + page.ago(Updates.checkedTs)
                   + (Updates.count > 0 ? " · " + Updates.repo.length + " système, " + Updates.aur.length + " AUR, " + Updates.flatpak.length + " Flatpak" : ""))
            icon: "download"
            Row {
                spacing: 8
                // « En direct » seulement pendant une mise à jour (le journal ne sert qu'à ce moment-là).
                ReglagesBouton {
                    visible: Updates.running
                    label: "En direct"
                    icon: "terminal"
                    onClicked: Updates.openLive("pc", "")
                }
                ReglagesBouton {
                    label: "Vérifier"
                    icon: "refresh"
                    enabled: !Updates.busy
                    onClicked: Updates.check()
                }
                ReglagesBouton {
                    label: "Mettre à jour"
                    primary: true
                    enabled: !Updates.busy && Updates.count > 0
                    onClicked: Updates.run()
                }
            }
        }

        // Progression (barre fine aux couleurs de l'île) pendant une mise à jour.
        Item {
            visible: Updates.running
            width: parent.width
            height: 18
            Rectangle {
                x: 12
                width: parent.width - 24
                anchors.verticalCenter: parent.verticalCenter
                height: 4
                radius: Ui.shape(2)
                color: Theme.threadBg
                Rectangle {
                    height: parent.height
                    radius: Ui.shape(2)
                    width: parent.width * (Updates.total > 0 ? Updates.done / Updates.total : 0)
                    color: Theme.vermLit
                    Behavior on width { NumberAnimation { duration: Motion.fast } }
                }
            }
        }

        SettingsRow {
            visible: !Updates.busy && Updates.summary.length > 0
            name: Updates.ok === false ? "Dernière mise à jour échouée" : "Dernière mise à jour"
            status: Updates.summary
            icon: Updates.ok === false ? "alert" : "check"
            last: true
            ReglagesBouton {
                label: "Journal"
                onClicked: Quickshell.execDetached(["kitty", "-e", "less", "+G", Updates.logFile])
            }
        }
    }

    // ── DÉTAIL DES PAQUETS EN ATTENTE ──────────────────────────────────
    ReglagesGroupe {
        shown: Updates.count > 0
        title: "Paquets en attente"
        note: "Version installée → nouvelle version, par source."

        SettingsRow {
            visible: page.sensibles.length > 0
            name: "À surveiller"
            status: page.sensibles.join(", ") + " · un redémarrage sera sans doute nécessaire après la mise à jour."
            icon: "alert"
        }

        Column {
            width: parent.width
            Repeater {
                model: page.allPkgs ? page.pkgs : page.pkgs.slice(0, 12)
                delegate: Item {
                    id: ligne
                    required property var modelData
                    width: parent.width
                    height: 28
                    Text {
                        x: 14
                        anchors.verticalCenter: parent.verticalCenter
                        width: parent.width * 0.34
                        text: ligne.modelData.n
                        elide: Text.ElideRight
                        color: Theme.bright; font.family: Theme.fontUi; font.pixelSize: 12; font.weight: Font.DemiBold
                    }
                    Text {
                        x: parent.width * 0.34 + 14
                        anchors.verticalCenter: parent.verticalCenter
                        width: parent.width * 0.5 - 14
                        text: ligne.modelData.o + "  →  " + ligne.modelData.v
                        elide: Text.ElideMiddle
                        color: Theme.subtle; font.family: Theme.fontUi; font.pixelSize: 11
                    }
                    Text {
                        anchors { right: parent.right; rightMargin: 14; verticalCenter: parent.verticalCenter }
                        text: ligne.modelData.src
                        color: ligne.modelData.src === "Système" ? Theme.subtle : Dyn.primary
                        font.family: Theme.fontUi; font.pixelSize: 11; font.weight: Font.DemiBold
                    }
                }
            }
        }

        SettingsRow {
            visible: page.pkgs.length > 12
            name: page.allPkgs ? "Réduire la liste" : "Voir les " + (page.pkgs.length - 12) + " autres paquets"
            icon: "list"
            last: true
            ReglagesBouton {
                label: page.allPkgs ? "Réduire" : "Tout voir"
                onClicked: page.allPkgs = !page.allPkgs
            }
        }
    }
}
