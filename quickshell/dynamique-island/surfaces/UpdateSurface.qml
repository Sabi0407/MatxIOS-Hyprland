pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import "../Singletons"
import "../components"

/**
 * Page Mises à jour, au dessin de Super+Y (centre de contrôle, ou clic sur la notification) : même travail que la fonction `update` du
 * .zshrc (pacman, AUR, Flatpak, nettoyage du cache), sans terminal. island-update.sh fait tout et publie son état (Updates) ; les droits
 * root passent par la fenêtre polkit. Cliquer une source ou l'avancement ouvre la fenêtre « Mises à jour en direct ».
 */
PillSurface {
    id: root

    mTop: 15
    mLeft: 17
    mRight: 17
    mBottom: 13
    titled: true
    implicitHeight: content.implicitHeight

    readonly property real gap: 8 * s
    readonly property real third: (content.width - 2 * gap) / 3
    property bool showList: false

    onOpenChanged: if (open) Updates.checkIfStale(30)
    Component.onCompleted: if (open) Updates.checkIfStale(30)

    /** « à l'instant », « il y a 12 min », « il y a 3 h », « 03/10 18:02 ». */
    function ago(iso) {
        const d = new Date(iso);
        if (!iso || isNaN(d.getTime()))
            return "Jamais vérifié";
        const m = Math.round((Date.now() - d.getTime()) / 60000);
        return "Vérifié " + (m < 1 ? "à l'instant" : m < 60 ? "il y a " + m + " min" : m < 1440 ? "il y a " + Math.round(m / 60) + " h"
            : "le " + Qt.formatDateTime(d, "dd/MM à HH:mm"));
    }
    /** Relance « il y a N min » tant que la page est ouverte. */
    property int tick: 0
    Timer { interval: 30000; repeat: true; running: root.open; onTriggered: root.tick++ }

    Column {
        id: content
        anchors.top: parent.top
        anchors.left: parent.left
        anchors.right: parent.right
        spacing: root.gap

        PageHead {
            s: root.s
            title: "MISES À JOUR"
            back: root.inCard
            onBacked: root.requestBack()
            info: Updates.checking ? "Recherche…" : (root.tick, root.ago(Updates.checkedTs))

            PageRefresh { s: root.s; visible: !Updates.running; busy: Updates.checking; onClicked: Updates.check() }
        }

        Row {
            spacing: root.gap

            Repeater {
                model: [{ step: "Système", name: "pacman", n: Updates.repo.length }, { step: "AUR", name: "AUR", n: Updates.aur.length }, { step: "Flatpak", name: "Flatpak", n: Updates.flatpak.length }]

                CaseMesure {
                    required property var modelData
                    s: root.s
                    width: root.third
                    clickable: true
                    value: Updates.known ? modelData.n : "—"
                    label: modelData.name
                    ink: modelData.n > 0 ? Theme.cream : Theme.subtle
                    onClicked: Updates.openLive("pc", modelData.step)
                }
            }
        }

        // ── En cours : étape, ligne courante, avancement
        Case {
            visible: Updates.running
            s: root.s
            width: parent.width
            height: 76 * root.s
            clickable: true
            onClicked: Updates.openLive("pc", Updates.step)

            Text {
                id: stepText
                anchors.left: parent.left
                anchors.leftMargin: 14 * root.s
                anchors.right: counter.left
                anchors.rightMargin: 8 * root.s
                anchors.top: parent.top
                anchors.topMargin: 12 * root.s
                elide: Text.ElideRight
                text: Updates.step.length ? Updates.stepLabel : "Préparation…"
                color: Theme.cream
                font.family: Theme.font
                font.pixelSize: 12.5 * root.s
                font.weight: Font.DemiBold
            }
            Text {
                id: counter
                anchors.right: parent.right
                anchors.rightMargin: 14 * root.s
                anchors.baseline: stepText.baseline
                text: Updates.total > 0 ? Updates.done + " / " + Updates.total : ""
                color: Theme.subtle
                font.family: Theme.font
                font.pixelSize: 10.5 * root.s
                font.weight: Font.Medium
                font.features: { "tnum": 1 }
            }
            Text {
                anchors.left: stepText.left
                anchors.right: counter.right
                anchors.top: stepText.bottom
                anchors.topMargin: 2 * root.s
                elide: Text.ElideRight
                text: Updates.line.length ? Updates.line : "Ne pas éteindre l'ordinateur"
                color: Theme.subtle
                font.family: Theme.font
                font.pixelSize: 10 * root.s
                font.weight: Font.Medium
            }
            Jauge {
                s: root.s
                anchors.left: stepText.left
                anchors.right: counter.right
                anchors.bottom: parent.bottom
                anchors.bottomMargin: 13 * root.s
                busy: Updates.total === 0
                frac: Updates.done / Math.max(1, Updates.total)
            }
        }

        // ── Au repos : l'action principale, ou « à jour »
        Case {
            id: main
            readonly property bool todo: Updates.count > 0
            visible: !Updates.running
            s: root.s
            width: parent.width
            height: 54 * root.s
            lit: todo
            clickable: todo && !Updates.runQueued
            onClicked: Updates.run()

            GlyphIcon {
                id: mainGlyph
                anchors.left: parent.left
                anchors.leftMargin: 16 * root.s
                anchors.verticalCenter: parent.verticalCenter
                width: 21 * root.s
                height: 21 * root.s
                name: main.todo ? "download" : (Updates.known ? "check" : "clock")
                color: main.todo ? Theme.cream : (Updates.known ? Theme.stateGood : Theme.subtle)
                stroke: 2
            }
            Column {
                anchors.left: mainGlyph.right
                anchors.leftMargin: 12 * root.s
                anchors.right: parent.right
                anchors.rightMargin: 14 * root.s
                anchors.verticalCenter: parent.verticalCenter
                spacing: 2 * root.s

                Text {
                    width: parent.width
                    elide: Text.ElideRight
                    text: main.todo ? "Tout mettre à jour" : (Updates.known ? "Le système est à jour" : "Pas encore vérifié")
                    color: Theme.cream
                    font.family: Theme.font
                    font.pixelSize: 12.5 * root.s
                    font.weight: Font.DemiBold
                }
                Text {
                    visible: main.todo
                    width: parent.width
                    elide: Text.ElideRight
                    text: Updates.runQueued ? "Démarre après la vérification"
                        : Updates.count + (Updates.count > 1 ? " paquets" : " paquet") + ", puis nettoyage"
                    color: Qt.alpha(Theme.cream, 0.85)
                    font.family: Theme.font
                    font.pixelSize: 10 * root.s
                    font.weight: Font.Medium
                }
            }
        }

        Row {
            spacing: root.gap

            CaseAction {
                s: root.s
                width: root.third
                glyph: "package"
                label: root.showList ? "Masquer" : "Paquets"
                main: root.showList && !dim
                dim: Updates.count === 0
                onClicked: root.showList = !root.showList
            }
            CaseAction {
                s: root.s
                width: root.third
                glyph: "list"
                label: "Journal"
                onClicked: Quickshell.execDetached(["kitty", "-e", "less", "+G", Updates.logFile])
            }
            CaseAction {
                s: root.s
                width: root.third
                glyph: "terminal"
                label: "Terminal"
                onClicked: Quickshell.execDetached(["kitty", "-e", "zsh", "-ic", "update"])
            }
        }

        // ── Paquets en attente
        Case {
            visible: root.showList && Updates.count > 0
            s: root.s
            width: parent.width
            height: Math.min(packages.implicitHeight, 172 * root.s) + 12 * root.s

            Flickable {
                anchors.fill: parent
                anchors.topMargin: 6 * root.s
                anchors.bottomMargin: 6 * root.s
                contentHeight: packages.implicitHeight
                clip: true
                boundsBehavior: Flickable.StopAtBounds

                Column {
                    id: packages
                    width: parent.width

                    Repeater {
                        model: root.showList ? Updates.repo.map(p => [p, ""]).concat(Updates.aur.map(p => [p, "AUR"]), Updates.flatpak.map(p => [p, "Flatpak"])) : []

                        Item {
                            id: pkg
                            required property var modelData
                            width: packages.width
                            height: 24 * root.s

                            Text {
                                id: pkgName
                                anchors.left: parent.left
                                anchors.leftMargin: 14 * root.s
                                anchors.verticalCenter: parent.verticalCenter
                                width: Math.min(implicitWidth, pkg.width * 0.42)
                                elide: Text.ElideRight
                                text: pkg.modelData[1] === "Flatpak" ? pkg.modelData[0].name.split(".").pop() : pkg.modelData[0].name
                                color: Theme.cream
                                font.family: Theme.font
                                font.pixelSize: 11 * root.s
                                font.weight: Font.Medium
                            }
                            Text {
                                anchors.left: pkgName.right
                                anchors.leftMargin: 6 * root.s
                                anchors.baseline: pkgName.baseline
                                text: pkg.modelData[1]
                                color: Theme.subtle
                                font.family: Theme.font
                                font.pixelSize: 10 * root.s
                                font.weight: Font.Medium
                            }
                            Text {
                                anchors.right: parent.right
                                anchors.rightMargin: 14 * root.s
                                anchors.baseline: pkgName.baseline
                                width: Math.min(implicitWidth, pkg.width * 0.38)
                                horizontalAlignment: Text.AlignRight
                                elide: Text.ElideLeft
                                text: pkg.modelData[0].new || ""
                                color: Theme.subtle
                                font.family: Theme.font
                                font.pixelSize: 10 * root.s
                                font.weight: Font.Medium
                                font.features: { "tnum": 1 }
                            }
                        }
                    }
                }
            }
        }

        // ── Résultat de la dernière mise à jour
        Text {
            visible: !Updates.busy && Updates.summary.length > 0
            width: parent.width
            horizontalAlignment: Text.AlignHCenter
            wrapMode: Text.WordWrap
            text: Updates.summary
            color: Updates.ok === false ? Theme.stateBad : (Updates.reboot ? Theme.stateMid : Theme.subtle)
            font.family: Theme.font
            font.pixelSize: 10.5 * root.s
            font.weight: Font.Medium
        }
    }
}
