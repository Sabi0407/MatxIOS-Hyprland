pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import "../Singletons"

/**
 * Fenêtre « Git » (Mod+Alt+G, ou clic sur la bulle GitHub) : pour Perso,
 * Cours, Dotfiles et Dotfiles publics (savpub : export anonymisé + scan avant les commits), l'état (fichiers modifiés, commits pas encore envoyés)
 * et les 10 derniers commits. Boutons :
 *   Synchroniser          un commit par fichier + push de ce dépôt (git-sync.sh)
 *   Annuler le dernier    git reset --soft HEAD~1, seulement si ce commit
 *   commit                n'est pas encore envoyé (fichiers gardés)
 *   Tout synchroniser     les trois premiers dépôts (dotfiles : saveconfig avant) ; le dépôt public se publie depuis sa propre carte
 * Échap ferme.
 */
Rectangle {
    id: win
    property real s: 1
    signal closeRequested()
    gradient: Gradient {
        GradientStop { position: 0.0; color: Ui.winTop }
        GradientStop { position: 1.0; color: Ui.winBot }
    }
    readonly property real pad: (Ui.material ? 24 : 18) * s

    focus: true
    Keys.onEscapePressed: win.closeRequested()
    Component.onCompleted: GitSync.refresh()
    onVisibleChanged: if (visible) GitSync.refresh()

    component PillBtn: CardButton {
        property bool accent: false
        s: win.s
        height: 28 * win.s
        primary: accent
        fontPx: 10.5
        fontFamily: Theme.fontUi
    }

    // ── En-tête
    Item {
        id: header
        x: win.pad
        y: win.pad
        width: win.width - 2 * win.pad
        height: 46 * win.s
        AppTitle {
            anchors.verticalCenter: parent.verticalCenter
            s: win.s
            icon: "git"
            title: "GitHub"
            subtitle: GitSync.running ? (GitSync.repo + " · " + GitSync.step + "…")
                : GitSync.undoMsg.length ? GitSync.undoMsg
                : "Synchro auto chaque soir à 21:30 · un commit par fichier"
        }
        PillBtn {
            anchors.right: parent.right
            anchors.verticalCenter: parent.verticalCenter
            label: GitSync.running ? "Synchro…" : "Tout synchroniser"
            icon: "refresh"
            accent: true
            dim: GitSync.running
            onClicked: GitSync.sync([])
        }
    }

    // ── Un bloc par dépôt
    Flickable {
        x: win.pad
        y: header.y + header.height + 14 * win.s
        width: win.width - 2 * win.pad
        height: win.height - y - win.pad
        contentHeight: repoCol.implicitHeight
        clip: true
        boundsBehavior: Flickable.StopAtBounds

        Column {
            id: repoCol
            width: parent.width
            spacing: 12 * win.s

            Repeater {
                model: GitSync.repos
                Rectangle {
                    id: card
                    required property var modelData
                    width: repoCol.width
                    height: cardCol.implicitHeight + 24 * win.s
                    radius: Ui.rCard
                    gradient: Gradient {
                        GradientStop { position: 0; color: Ui.card }
                        GradientStop { position: 1; color: Ui.cardBotFill }
                    }
                    border.width: Ui.flat ? (0) : (1)
                    border.color: Ui.cardRim

                    Column {
                        id: cardCol
                        x: 14 * win.s
                        y: 12 * win.s
                        width: parent.width - 28 * win.s
                        spacing: 8 * win.s

                        Item {
                            width: parent.width
                            height: 30 * win.s
                            Column {
                                anchors.verticalCenter: parent.verticalCenter
                                Text {
                                    text: card.modelData.name
                                    color: Theme.cream
                                    font.family: Theme.fontUi
                                    font.pixelSize: 13 * win.s
                                    font.weight: Font.Bold
                                }
                                Text {
                                    text: (card.modelData.changes > 0 ? card.modelData.changes + " fichier(s) modifié(s)" : "Aucun changement")
                                        + " · " + (card.modelData.ahead > 0 ? card.modelData.ahead + " commit(s) pas encore envoyé(s)" : "tout est envoyé")
                                    color: card.modelData.changes > 0 || card.modelData.ahead > 0 ? Theme.vermLit : Theme.subtle
                                    font.family: Theme.fontUi
                                    font.pixelSize: 9.5 * win.s
                                }
                            }
                            Row {
                                anchors.right: parent.right
                                anchors.verticalCenter: parent.verticalCenter
                                spacing: 8 * win.s
                                PillBtn {
                                    label: "Annuler les commits non envoyés"
                                    icon: "undo"
                                    danger: true
                                    dim: card.modelData.ahead < 1 || GitSync.running
                                    onClicked: GitSync.undo(card.modelData.key)
                                }
                                PillBtn {
                                    label: "Synchroniser"
                                    icon: "refresh"
                                    accent: true
                                    dim: GitSync.running || (card.modelData.changes < 1 && card.modelData.ahead < 1)
                                    onClicked: GitSync.sync([card.modelData.key])
                                }
                            }
                        }

                        Repeater {
                            model: card.modelData.commits
                            Row {
                                id: cr
                                required property var modelData
                                required property int index
                                width: cardCol.width
                                spacing: 10 * win.s
                                Text {
                                    width: 62 * win.s
                                    text: cr.modelData.h
                                    color: cr.index < card.modelData.ahead ? Theme.vermLit : Ui.faintText
                                    font.family: Theme.fontUi
                                    font.pixelSize: 10 * win.s
                                    font.features: { "tnum": 1 }
                                }
                                Text {
                                    width: 130 * win.s
                                    text: cr.modelData.d
                                    color: Ui.faintText
                                    font.family: Theme.fontUi
                                    font.pixelSize: 10 * win.s
                                    elide: Text.ElideRight
                                }
                                Text {
                                    width: cardCol.width - 220 * win.s
                                    text: cr.modelData.s + (cr.index < card.modelData.ahead ? "   · pas envoyé" : "")
                                    color: Theme.subtle
                                    font.family: Theme.fontUi
                                    font.pixelSize: 10 * win.s
                                    elide: Text.ElideRight
                                }
                            }
                        }
                    }
                }
            }
        }
    }
}
