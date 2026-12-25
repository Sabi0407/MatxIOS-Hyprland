pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import "../Singletons"
import "../components"

/**
 * 更 MISE À JOUR (Réglages › Système) : même travail que la fonction
 * `update` du .zshrc (pacman, AUR, Flatpak, nettoyage du cache), sans
 * terminal. island-update.sh fait tout et publie son état (Updates) ; les
 * droits root passent par la fenêtre polkit. La page affiche ce qui est
 * disponible, l'étape en cours avec sa progression, puis le résultat. La
 * notification "mises à jour disponibles" vient du timer systemd.
 */
SettingsSurface {
    id: root

    backSurface: "maj"
    implicitHeight: content.implicitHeight

    property bool showList: false

    onOpenChanged: if (open) Updates.checkIfStale(30)
    Component.onCompleted: if (open) Updates.checkIfStale(30)

    // Seules les rangées visibles entrent dans la navigation clavier.
    rows: [
        { item: updateRow, kind: "activate", activate: function () { Updates.run(); } },
        { item: listRow, kind: "activate", activate: function () { root.showList = !root.showList; } },
        { item: checkRow, kind: "activate", activate: function () { Updates.check(); } },
        { item: logRow, kind: "activate", activate: function () {
            Quickshell.execDetached(["kitty", "-e", "less", "+G", Updates.logFile]);
        } },
        { item: termRow, kind: "activate", activate: function () {
            Quickshell.execDetached(["kitty", "-e", "zsh", "-ic", "update"]);
        }, last: true }
    ].filter(function (r) { return r.item.visible; })

    function countText(n) {
        // Pendant la recherche, ne pas laisser l'ancien chiffre (« À jour »)
        // puis le voir basculer d'un coup : on affiche que ça cherche.
        if (Updates.checking) return "recherche…";
        if (!Updates.known) return "—";
        return n > 0 ? n + (n > 1 ? " disponibles" : " disponible") : "À jour";
    }
    function countColor(n) {
        if (Updates.checking) return Theme.subtle;
        if (!Updates.known) return Theme.faint;
        return n > 0 ? Theme.cream : Theme.stateGood;
    }
    /** "à l'instant", "il y a 12 min", "il y a 3 h", "03/10 18:02". */
    function fmtAgo(iso) {
        if (!iso) return "jamais";
        var d = new Date(iso);
        if (isNaN(d.getTime())) return "—";
        var m = Math.round((Date.now() - d.getTime()) / 60000);
        if (m < 1) return "à l'instant";
        if (m < 60) return "il y a " + m + " min";
        if (m < 24 * 60) return "il y a " + Math.round(m / 60) + " h";
        return ("0" + d.getDate()).slice(-2) + "/" + ("0" + (d.getMonth() + 1)).slice(-2)
            + " " + ("0" + d.getHours()).slice(-2) + ":" + ("0" + d.getMinutes()).slice(-2);
    }
    // Rafraîchit "il y a N min" pendant que la page est ouverte.
    property int tick: 0
    Timer { interval: 30000; repeat: true; running: root.open; onTriggered: root.tick++ }

    Column {
        id: content
        anchors.top: parent.top
        anchors.left: parent.left
        anchors.right: parent.right
        spacing: 0

        SettingsHeader {
            s: root.s
            title: "MISE À JOUR"
            showBack: true
        }

        Item { width: 1; height: 8 * root.s }

        // ── Ce qui est disponible
        InfoLine {
            s: root.s
            glyph: "drive"
            label: "MAJ · pacman"
            clickable: true
            onClicked: Updates.openLive("pc", "Système")
            value: root.countText(Updates.repo.length)
            valueColor: root.countColor(Updates.repo.length)
        }
        InfoLine {
            s: root.s
            glyph: "layers"
            label: "AUR"
            clickable: true
            onClicked: Updates.openLive("pc", "AUR")
            value: root.countText(Updates.aur.length)
            valueColor: root.countColor(Updates.aur.length)
        }
        InfoLine {
            s: root.s
            glyph: "app-window"
            label: "Flatpak"
            clickable: true
            onClicked: Updates.openLive("pc", "Flatpak")
            value: root.countText(Updates.flatpak.length)
            valueColor: root.countColor(Updates.flatpak.length)
        }
        InfoLine {
            s: root.s
            glyph: "clock"
            label: "Dernière vérification"
            value: Updates.checking ? "en cours…" : (root.tick, root.fmtAgo(Updates.checkedTs))
            valueColor: Updates.checking ? Theme.subtle : Theme.cream
        }

        // ── Liste des paquets (repliable)
        Item {
            width: parent.width
            height: root.showList && Updates.count > 0 ? listView.height + 8 * root.s : 0
            visible: height > 0
            clip: true
            Behavior on height { NumberAnimation { duration: Motion.fast; easing.type: Motion.easeStandard } }

            Rectangle {
                id: listView
                x: 8 * root.s
                y: 8 * root.s
                width: parent.width - 16 * root.s
                height: Math.min(pkgCol.implicitHeight, 6 * 22 * root.s) + 12 * root.s
                radius: 12 * root.s
                color: Theme.frameBg
                border.width: 1
                border.color: Theme.frameBorder

                Flickable {
                    anchors.fill: parent
                    anchors.margins: 6 * root.s
                    contentHeight: pkgCol.implicitHeight
                    clip: true
                    boundsBehavior: Flickable.StopAtBounds
                    Column {
                        id: pkgCol
                        width: parent.width
                        Repeater {
                            model: Updates.repo.map(function (p) { return [p, ""]; })
                                .concat(Updates.aur.map(function (p) { return [p, "AUR"]; }))
                                .concat(Updates.flatpak.map(function (p) { return [p, "Flatpak"]; }))
                            delegate: Item {
                                required property var modelData
                                width: pkgCol.width
                                height: 22 * root.s
                                Row {
                                    anchors.left: parent.left
                                    anchors.leftMargin: 8 * root.s
                                    anchors.verticalCenter: parent.verticalCenter
                                    spacing: 6 * root.s
                                    Text {
                                        anchors.verticalCenter: parent.verticalCenter
                                        text: Updates.label(modelData[0].name)
                                        color: Theme.cream
                                        font.family: Theme.font
                                        font.pixelSize: 10.5 * root.s
                                        width: Math.min(implicitWidth, pkgCol.width * 0.5)
                                        elide: Text.ElideRight
                                    }
                                    Text {
                                        visible: modelData[1].length > 0
                                        anchors.verticalCenter: parent.verticalCenter
                                        text: modelData[1].toUpperCase()
                                        color: Theme.faint
                                        font.family: Theme.font
                                        font.pixelSize: 10 * root.s
                                        font.weight: Font.DemiBold
                                        font.letterSpacing: 0.6 * root.s
                                    }
                                }
                                Text {
                                    anchors.right: parent.right
                                    anchors.rightMargin: 8 * root.s
                                    anchors.verticalCenter: parent.verticalCenter
                                    width: Math.min(implicitWidth, pkgCol.width * 0.45)
                                    horizontalAlignment: Text.AlignRight
                                    elide: Text.ElideLeft
                                    text: (modelData[0].old ? modelData[0].old + " → " : "") + modelData[0].new
                                    color: Theme.subtle
                                    font.family: Theme.font
                                    font.pixelSize: 10 * root.s
                                    font.features: { "tnum": 1 }
                                }
                            }
                        }
                    }
                }
            }
        }

        Item { width: 1; height: 6 * root.s }
        Rectangle { width: parent.width; height: 1; color: Ui.flat ? "transparent" : Theme.hair }
        Item { width: 1; height: 6 * root.s }

        // ── Mise à jour en cours : étape, ligne courante, progression
        Column {
            width: parent.width
            visible: Updates.running
            spacing: 6 * root.s
            topPadding: 4 * root.s
            bottomPadding: 10 * root.s

            Item {
                x: 16 * root.s
                width: parent.width - 32 * root.s
                height: stepText.implicitHeight
                // Un clic sur l'étape en cours ouvre la fenêtre « Mises à jour en direct » (journal en temps réel), au centre.
                MouseArea {
                    anchors.fill: parent
                    cursorShape: Qt.PointingHandCursor
                    onClicked: Updates.openLive("pc", Updates.step)
                }
                Text {
                    id: stepText
                    anchors.left: parent.left
                    text: Updates.step.length > 0 ? Updates.stepLabel : "Préparation…"
                    color: Theme.cream
                    font.family: Theme.font
                    font.pixelSize: 11.5 * root.s
                    font.weight: Font.DemiBold
                }
                Text {
                    anchors.right: parent.right
                    anchors.baseline: stepText.baseline
                    visible: Updates.total > 0
                    text: Updates.done + " / " + Updates.total
                    color: Theme.subtle
                    font.family: Theme.font
                    font.pixelSize: 10.5 * root.s
                    font.features: { "tnum": 1 }
                }
            }
            Text {
                x: 16 * root.s
                width: parent.width - 32 * root.s
                text: Updates.line.length > 0 ? Updates.line : " "
                elide: Text.ElideRight
                color: Theme.faint
                font.family: Theme.font
                font.pixelSize: 10 * root.s
            }
            Rectangle {
                x: 16 * root.s
                width: parent.width - 32 * root.s
                height: 3 * root.s
                radius: height / 2
                color: Theme.threadBg
                clip: true
                // Progression réelle quand pacman la donne…
                BarFill {
                    visible: Updates.total > 0
                    width: parent.width * Math.min(1, Updates.done / Math.max(1, Updates.total))
                    height: parent.height
                    radius: parent.radius
                    Behavior on width { NumberAnimation { duration: Motion.standard } }
                }
                // …sinon balayage indéterminé.
                BarFill {
                    id: sweep
                    visible: Updates.total === 0
                    width: parent.width * 0.3
                    height: parent.height
                    radius: parent.radius
                    NumberAnimation on x {
                        running: Updates.running && Updates.total === 0
                        loops: Animation.Infinite
                        from: -sweep.width
                        to: sweep.parent.width
                        duration: Motion.ms(1400)
                        easing.type: Easing.InOutSine
                    }
                }
            }
        }

        // ── Actions
        SettingsRow {
            id: updateRow
            surface: root
            visible: Updates.running || Updates.count > 0
            name: Updates.running ? "Mise à jour en cours…" : "Mettre à jour"
            sub: Updates.running ? "Ne pas éteindre l'ordinateur"
                : Updates.count + (Updates.count > 1 ? " paquets" : " paquet") + ", puis nettoyage (clean)"
            GlyphIcon {
                id: updGlyph
                width: 16 * root.s
                height: 16 * root.s
                name: Updates.running ? "refresh" : "download"
                color: root.focusRowItem === updateRow ? Theme.cream : Theme.iconDim
                stroke: 1.9
                RotationAnimator {
                    target: updGlyph
                    running: Updates.running
                    from: 0
                    to: 360
                    duration: Motion.ms(900)
                    loops: Animation.Infinite
                    onRunningChanged: if (!running) updGlyph.rotation = 0
                }
            }
        }

        SettingsRow {
            id: listRow
            surface: root
            visible: Updates.count > 0 && !Updates.running
            name: root.showList ? "Masquer les paquets" : "Voir les paquets"
            GlyphIcon {
                width: 16 * root.s
                height: 16 * root.s
                name: root.showList ? "chevron-up" : "chevron-down"
                color: root.focusRowItem === listRow ? Theme.cream : Theme.iconDim
                stroke: 1.9
            }
        }

        SettingsRow {
            id: checkRow
            surface: root
            visible: !Updates.running
            name: Updates.checking ? "Recherche…" : "Rechercher"
            GlyphIcon {
                id: checkGlyph
                width: 16 * root.s
                height: 16 * root.s
                name: "refresh"
                color: root.focusRowItem === checkRow ? Theme.cream : Theme.iconDim
                stroke: 1.9
                RotationAnimator {
                    target: checkGlyph
                    running: Updates.checking
                    from: 0
                    to: 360
                    duration: Motion.ms(900)
                    loops: Animation.Infinite
                    onRunningChanged: if (!running) checkGlyph.rotation = 0
                }
            }
        }

        SettingsRow {
            id: logRow
            surface: root
            name: "Journal"
            GlyphIcon {
                width: 16 * root.s
                height: 16 * root.s
                name: "chevron-right"
                color: root.focusRowItem === logRow ? Theme.cream : Theme.iconDim
                stroke: 1.9
            }
        }

        SettingsRow {
            id: termRow
            surface: root
            name: "Dans un terminal"
            last: true
            GlyphIcon {
                width: 16 * root.s
                height: 16 * root.s
                name: "chevron-right"
                color: root.focusRowItem === termRow ? Theme.cream : Theme.iconDim
                stroke: 1.9
            }
        }

        // ── Résultat
        Text {
            visible: !Updates.busy && Updates.summary.length > 0
            width: parent.width
            horizontalAlignment: Text.AlignHCenter
            wrapMode: Text.WordWrap
            text: (Updates.ok === true ? "✓ " : "") + Updates.summary
            color: Updates.ok === false ? Theme.stateBad
                : (Updates.reboot ? Theme.stateMid : Theme.stateGood)
            font.family: Theme.font
            font.pixelSize: 10.5 * root.s
            topPadding: 10 * root.s
            bottomPadding: 4 * root.s
        }
    }
}
