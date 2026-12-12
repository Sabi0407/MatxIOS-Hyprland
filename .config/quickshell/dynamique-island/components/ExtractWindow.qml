pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import "../Singletons"

/**
 * Petite fenêtre « Extraction » (clic droit Thunar → Extraire ici) : suit la
 * progression de l'extraction lancée par Archiver (archive.sh extract), avec
 * Pause / Reprendre et Annuler. Même fond que les autres fenêtres de l'île
 * (Ui.winTop / winBot, Material ou Glass).
 *   archive protégée : champ mot de passe + Réessayer
 *   terminée         : Ouvrir le dossier / Fermer (se ferme seule au bout de 4 s)
 *   Échap : fermer (pendant l'extraction : annuler) · Espace : pause / reprise
 */
Rectangle {
    id: win

    property real s: Math.max(0.85, Math.min(1.2, width / 400))
    readonly property real pad: (Ui.material ? 20 : 16) * s
    signal closeRequested()

    readonly property bool done: Archiver.lastOut.length > 0 && !Archiver.running && Archiver.items.length === 0 && Archiver.error.length === 0
    readonly property bool failed: !Archiver.running && Archiver.error.length > 0
    readonly property string outName: Archiver.lastOut.substring(Archiver.lastOut.lastIndexOf("/") + 1)

    gradient: Gradient {
        GradientStop { position: 0.0; color: Ui.winTop }
        GradientStop { position: 1.0; color: Ui.winBot }
    }
    focus: true
    Keys.onEscapePressed: win.done || win.failed ? win.closeRequested() : Archiver.cancel()
    Keys.onSpacePressed: if (Archiver.running) Archiver.togglePause()

    // Annulation : rien à signaler, la fenêtre se ferme et la liste est vidée.
    onFailedChanged: if (failed && Archiver.error === "Extraction annulée") { Archiver.clear(); win.closeRequested(); }

    // Fermeture automatique après une extraction réussie.
    Timer {
        id: autoClose
        interval: 4000
        running: win.done
        onTriggered: win.closeRequested()
    }

    component Btn: CardButton {
        s: win.s
        height: 32 * win.s
        fontPx: 11.5
        fontFamily: Theme.fontUi
    }

    Column {
        anchors.fill: parent
        anchors.margins: win.pad
        spacing: 10 * win.s

        // ── Titre : icône, action, archive en cours
        Row {
            width: parent.width
            spacing: 10 * win.s
            GlyphIcon {
                anchors.verticalCenter: parent.verticalCenter
                width: 20 * win.s
                height: 20 * win.s
                name: win.done ? "check" : win.failed ? "close" : "archive"
                color: win.done ? Theme.stateGood : win.failed ? Theme.stateBad : Theme.vermLit
                stroke: 1.8
            }
            Column {
                anchors.verticalCenter: parent.verticalCenter
                width: parent.width - 30 * win.s
                spacing: 2 * win.s
                Text {
                    width: parent.width
                    elide: Text.ElideRight
                    text: win.done ? "Extraction terminée"
                        : win.failed ? (Archiver.needPassword ? "Mot de passe requis" : "Extraction échouée")
                        : Archiver.paused ? "Extraction en pause" : "Extraction en cours"
                    color: Theme.cream
                    font.family: Theme.fontUi
                    font.pixelSize: 13.5 * win.s
                    font.weight: Font.DemiBold
                }
                Text {
                    width: parent.width
                    elide: Text.ElideMiddle
                    text: win.done ? (Archiver.lastCount > 1 ? Archiver.lastCount + " archives → " + win.outName : win.outName)
                        : win.failed ? Archiver.error
                        : Archiver.currentName.length ? Archiver.currentName
                        : Archiver.items.length ? Archiver.items[0].name : ""
                    color: win.failed ? Theme.stateBad : Theme.subtle
                    font.family: Theme.fontUi
                    font.pixelSize: 11 * win.s
                }
            }
        }

        // ── Barre de progression (grisée en pause)
        Rectangle {
            width: parent.width
            height: 5 * win.s
            radius: height / 2
            color: Theme.threadBg
            visible: Archiver.running || win.done
            Rectangle {
                width: parent.width * (win.done ? 1 : Math.min(1, Archiver.pct / 100))
                height: parent.height
                radius: parent.radius
                opacity: Archiver.paused ? 0.45 : 1
                gradient: Gradient {
                    orientation: Gradient.Horizontal
                    GradientStop { position: 0.0; color: win.done ? Theme.stateGood : Theme.vermDeep }
                    GradientStop { position: 1.0; color: win.done ? Theme.stateGood : Theme.vermLit }
                }
                Behavior on width { NumberAnimation { duration: Motion.standard } }
                Behavior on opacity { NumberAnimation { duration: Motion.fast } }
            }
        }
        Text {
            width: parent.width
            visible: Archiver.running
            text: Archiver.paused ? Archiver.pct + " % · en pause"
                : Archiver.pct + " %" + (Archiver.eta >= 0 ? " · " + Archiver.fmtDur(Archiver.eta) + " restant" : "")
                  + (Archiver.speed > 0 ? " · " + Archiver.speed.toFixed(0) + " Mo/s" : "")
            color: Archiver.paused ? Theme.vermLit : Theme.subtle
            font.family: Theme.fontUi
            font.pixelSize: 11 * win.s
            font.features: { "tnum": 1 }
        }

        // ── Destination : « ici » = le dossier de l'archive
        Text {
            width: parent.width
            visible: Archiver.running || win.failed
            elide: Text.ElideMiddle
            text: "Dans : " + (Archiver.outDir.length ? Archiver.outDir : "à côté de chaque archive")
            color: Theme.subtle
            font.family: Theme.fontUi
            font.pixelSize: 10.5 * win.s
        }

        // ── Mot de passe (archive protégée)
        Rectangle {
            width: parent.width
            height: 30 * win.s
            radius: height / 2
            visible: win.failed && Archiver.needPassword
            color: Theme.frameBg
            border.width: 1
            border.color: pwField.activeFocus ? Qt.alpha(Theme.vermLit, 0.6) : Theme.frameBorder
            TextInput {
                id: pwField
                anchors.fill: parent
                anchors.leftMargin: 14 * win.s
                anchors.rightMargin: 14 * win.s
                verticalAlignment: TextInput.AlignVCenter
                clip: true
                echoMode: TextInput.Password
                passwordCharacter: "•"
                color: Theme.cream
                selectionColor: Qt.alpha(Theme.vermLit, 0.4)
                font.family: Theme.fontUi
                font.pixelSize: 11.5 * win.s
                text: Archiver.password
                onTextEdited: Archiver.password = text
                onVisibleChanged: if (visible) { text = ""; forceActiveFocus(); }
                Keys.onReturnPressed: Archiver.start()
                Keys.onEnterPressed: Archiver.start()
                Keys.onEscapePressed: win.closeRequested()
            }
        }

        // ── Boutons
        Row {
            spacing: 8 * win.s
            layoutDirection: Qt.RightToLeft
            width: parent.width
            // RightToLeft : le premier élément est à droite.
            Btn {
                visible: Archiver.running
                label: "Annuler"; icon: "close"; danger: true
                onClicked: Archiver.cancel()
            }
            Btn {
                visible: Archiver.running
                label: Archiver.paused ? "Reprendre" : "Pause"
                icon: Archiver.paused ? "play" : "pause"
                primary: true
                onClicked: Archiver.togglePause()
            }
            Btn {
                visible: win.failed && Archiver.needPassword
                label: "Réessayer"; icon: "download"; primary: true
                onClicked: Archiver.start()
            }
            Btn {
                visible: win.failed
                label: "Fermer"; icon: "close"
                onClicked: { Archiver.clear(); win.closeRequested(); }
            }
            Btn {
                visible: win.done
                label: "Ouvrir le dossier"; icon: "folder"; primary: true
                onClicked: { Archiver.show(Archiver.lastOut); win.closeRequested(); }
            }
            Btn {
                visible: win.done
                label: "Fermer"; icon: "close"
                onClicked: win.closeRequested()
            }
        }
    }
}
