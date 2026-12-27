pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Widgets
import "../Singletons"

/**
 * Page « À propos » de la fenêtre Réglages : une seule carte (photo, nom, système, quatre chiffres clés, puis modèle,
 * processeur, batterie, paquets, dernières mise à jour et sauvegardes en petites lignes), puis les liens (doc Obsidian,
 * dépôt dotfiles). Export / import des réglages de l'île : menu ⋮ de l'en-tête de la fenêtre (ReglagesPanel).
 */
Column {
    id: page

    property string tab: ""

    width: parent ? parent.width : 0
    spacing: Ui.pageGap

    property var info: ({})

    Process {
        id: probe
        running: true
        command: ["bash", "-c", `
            j() { jq -Rn --arg v "$2" "{\\"$1\\": \\$v}"; }
            {
              j host "$(cat /etc/hostname 2>/dev/null)"
              j model "$(cat /sys/devices/virtual/dmi/id/product_name 2>/dev/null)"
              j vendor "$(cat /sys/devices/virtual/dmi/id/sys_vendor 2>/dev/null)"
              j cpu "$(grep -m1 'model name' /proc/cpuinfo | cut -d: -f2- | sed 's/^ *//')"
              j ram "$(free -h --si | awk '/^Mem/ {print $2 " (" $3 " utilisés)"}')"
              j os "$(. /etc/os-release 2>/dev/null; echo $NAME)"
              j kernel "$(uname -r)"
              j hypr "$(hyprctl version 2>/dev/null | head -1 | awk '{print $2}')"
              j qs "$(qs --version 2>/dev/null | head -1 | awk '{print $2}')"
              j pkgs "$(pacman -Qq 2>/dev/null | wc -l)"
              j aur "$(pacman -Qqm 2>/dev/null | wc -l)"
              j flatpak "$(flatpak list --app 2>/dev/null | wc -l)"
              j up "$(uptime -p | sed 's/^up //; s/ hours\\?/ h/; s/ minutes\\?/ min/; s/ days\\?/ j/; s/ weeks\\?/ sem/')"
              j disk "$(df -h --output=used,size,pcent / | tail -1 | awk '{print $1 " / " $2 " (" $3 ")"}')"
              j save "$(grep -hE 'SUCCES' "$HOME/.config/saveconfig.log" 2>/dev/null | tail -1 | cut -c1-16)"
              j repo "$(git -C "$HOME/dotfiles" remote get-url origin 2>/dev/null | sed -E 's#^git@[^:]+:#https://github.com/#; s#\\.git$##')"
            } | jq -s 'add'
        `]
        stdout: StdioCollector { onStreamFinished: { try { page.info = JSON.parse(this.text); } catch (e) {} } }
    }

    function since(d) {
        if (!d) return "jamais";
        var days = Math.floor((Date.now() - d.getTime()) / 86400000);
        return days <= 0 ? "aujourd'hui" : days === 1 ? "hier" : "il y a " + days + " jours";
    }
    function sinceIso(iso) { return iso ? page.since(new Date(iso)) : "jamais"; }
    function v(k) { return page.info[k] || "…"; }

    // Valeur alignée à droite dans une ligne
    component Val: Text {
        color: Theme.cream
        font.family: Theme.fontUi
        font.pixelSize: 12
        font.weight: Font.DemiBold
        horizontalAlignment: Text.AlignRight
    }

    // ── Carte d'identité : photo, nom@machine, puces (distribution, Hyprland, noyau) et quatre chiffres clés
    readonly property string userName: Quickshell.env("USER") || "your-user"
    readonly property string avatarPath: Quickshell.env("HOME") + "/.local/share/dynamique-island/avatar.jpg"
    Rectangle {
        id: hero
        width: parent.width
        height: heroCol.implicitHeight + 40
        radius: Ui.shape(Ui.material ? 28 : 20)
        color: Ui.material ? Ui.card : "transparent"
        border.width: Ui.material ? 0 : 1
        border.color: Ui.cardRim

        Column {
            id: heroCol
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.top: parent.top
            anchors.margins: 20
            spacing: 18

            Row {
                spacing: 20
                ClippingRectangle {
                    width: 104; height: 104; radius: 52
                    color: Qt.alpha(Ui.accent, 0.28)
                    border.width: 3
                    border.color: Qt.alpha(Ui.accent, 0.85)
                    Text {
                        anchors.centerIn: parent
                        visible: heroImg.status !== Image.Ready
                        text: page.userName.charAt(0).toUpperCase()
                        color: Theme.bright; font.family: Theme.fontUi; font.pixelSize: 42; font.weight: Font.Bold
                    }
                    Image {
                        id: heroImg
                        anchors.fill: parent
                        source: "file://" + page.avatarPath
                        fillMode: Image.PreserveAspectCrop
                        asynchronous: true
                        visible: status === Image.Ready
                    }
                }
                Column {
                    anchors.verticalCenter: parent.verticalCenter
                    spacing: 8
                    Text {
                        text: page.userName + "@" + page.v("host")
                        color: Theme.bright; font.family: Theme.fontUi; font.pixelSize: 26; font.weight: Font.Bold
                    }
                    Flow {
                        width: Math.max(120, hero.width - 40 - 104 - 20)
                        spacing: 6
                        Repeater {
                            model: [
                                { t: page.info.os || "Arch Linux", i: "arch" },
                                { t: "Hyprland " + page.v("hypr"), i: "app-window" },
                                { t: "Noyau " + page.v("kernel"), i: "terminal" }
                            ]
                            delegate: Rectangle {
                                id: chip
                                required property var modelData
                                height: 24
                                width: chipRow.implicitWidth + 18
                                radius: Ui.shape(12)
                                color: Qt.alpha(Theme.cream, 0.10)
                                Row {
                                    id: chipRow
                                    anchors.centerIn: parent
                                    spacing: 6
                                    GlyphIcon { anchors.verticalCenter: parent.verticalCenter; width: 12; height: 12; name: chip.modelData.i; color: Theme.subtle; stroke: 1.6 }
                                    Text { anchors.verticalCenter: parent.verticalCenter; text: chip.modelData.t; color: Theme.cream; font.family: Theme.fontUi; font.pixelSize: 11 }
                                }
                            }
                        }
                    }
                }
            }

            Grid {
                width: parent.width
                columns: width < 520 ? 2 : 4
                spacing: 10
                readonly property real cw: (width - spacing * (columns - 1)) / columns
                Repeater {
                    model: [
                        { l: "Allumé depuis", v: page.v("up"), i: "clock" },
                        { l: "Paquets", v: page.v("pkgs"), i: "download" },
                        { l: "Mémoire", v: page.v("ram").split(" (")[0], i: "layers" },
                        { l: "Disque", v: page.v("disk").split(" / ")[0], i: "drive" }
                    ]
                    delegate: Rectangle {
                        id: stat
                        required property var modelData
                        width: parent.cw
                        height: 62
                        radius: Ui.shape(Ui.material ? 18 : 12)
                        color: Ui.material ? Ui.field : "transparent"
                        border.width: Ui.material ? 0 : 1
                        border.color: Ui.cardRim
                        Column {
                            anchors.left: parent.left
                            anchors.leftMargin: 14
                            anchors.right: parent.right
                            anchors.rightMargin: 10
                            anchors.verticalCenter: parent.verticalCenter
                            spacing: 3
                            Text { width: parent.width; text: stat.modelData.v; elide: Text.ElideRight; color: Theme.bright; font.family: Theme.fontUi; font.pixelSize: 16; font.weight: Font.Bold }
                            Text { width: parent.width; text: stat.modelData.l; elide: Text.ElideRight; color: Theme.subtle; font.family: Theme.fontUi; font.pixelSize: 11 }
                        }
                    }
                }
            }

            // Le reste en petites lignes (26/12/2026 : remplace les groupes Machine, Logiciels et Entretien, qui répétaient la carte).
            Grid {
                id: facts
                width: parent.width
                columns: width < 520 ? 1 : 2
                columnSpacing: 28
                rowSpacing: 7
                readonly property real cw: (width - columnSpacing * (columns - 1)) / columns
                Repeater {
                    model: [
                        { l: "Modèle", v: (page.v("vendor") + " " + page.v("model")).trim() },
                        { l: "Processeur", v: page.v("cpu") },
                        { l: "Batterie", v: !Battery.present ? "" : Battery.designSupported
                            ? "santé " + Math.round(100 * Battery.capacityWh / Math.max(1, Battery.energyFullDesign)) + " %" : Battery.pct + " %" },
                        { l: "Paquets", v: page.v("pkgs") + " · " + page.v("aur") + " AUR · " + page.v("flatpak") + " Flatpak" },
                        { l: "Dernière mise à jour", v: page.sinceIso(Updates.runTs) },
                        { l: "Sauvegarde USB", v: page.since(BackupUsb.lastOk) },
                        { l: "Dernier saveconfig", v: page.info.save ? page.sinceIso(page.info.save.replace(" ", "T")) : "jamais" }
                    ].filter(function (x) { return x.v.length > 0; })
                    delegate: Item {
                        id: fact
                        required property var modelData
                        width: facts.cw
                        height: 18
                        Text {
                            id: factL
                            anchors.left: parent.left
                            anchors.verticalCenter: parent.verticalCenter
                            text: fact.modelData.l
                            color: Theme.subtle
                            font.family: Theme.fontUi
                            font.pixelSize: 11
                        }
                        Val {
                            anchors.left: factL.right
                            anchors.leftMargin: 12
                            anchors.right: parent.right
                            anchors.verticalCenter: parent.verticalCenter
                            text: fact.modelData.v
                            elide: Text.ElideRight
                        }
                    }
                }
            }
        }
    }

    ReglagesGroupe {
        title: "Liens"
        adv: true
        SettingsRow {
            info: "Ouvre ton vault Obsidian Perso (notes du homelab et de la configuration)."
            name: "Ma documentation"
            icon: "obsidian"
            ReglagesBouton { label: "Ouvrir"; onClicked: Quickshell.execDetached(["obsidian", Quickshell.env("HOME") + "/Documents/Perso/"]) }
        }
        SettingsRow {
            info: "Ouvre ton dépôt de configuration (dotfiles)."
            name: "Dépôt dotfiles"
            status: page.info.repo || "GitHub"
            icon: "github"
            last: true
            ReglagesBouton { label: "Ouvrir"; enabled: !!page.info.repo; onClicked: Qt.openUrlExternally(page.info.repo) }
        }
    }
}
