import QtQuick
import QtQuick.Effects
import QtQuick.Shapes
import Quickshell
import Quickshell.Io
import Quickshell.Networking
import Quickshell.Services.Mpris
import "../Singletons"

/**
 * Après un enregistrement : nommer le clip tout de suite (Entrée), ou
 * garder le nom horodaté (Échap / bouton). Le champ prend le focus
 * clavier (voir keyboardFocus dans shell.qml, pill.recRenameOpen).
 */
CardFrame {
    id: rr
    /** L'île (Pill) : donnée par chaque utilisation (host: pill). */
    property var host: null
    s: host.s
    z: 10
    chrome: false
    shown: host.mode === "recrename"
    anchors.horizontalCenter: parent.horizontalCenter
    y: 0
    opacity: host.mode === "recrename" ? Math.pow(host.morphCloseness, 1.3) : 0
    visible: opacity > 0.01
    Behavior on opacity { NumberAnimation { duration: Motion.standard; easing.type: Motion.easeStandard } }
    width: 300 * host.s
    height: recRenameCol.implicitHeight + 28 * host.s
    onVisibleChanged: if (visible && host.recRenameOpen) { recNameInput.text = ""; recNameInput.forceActiveFocus(); }

    Column {
        id: recRenameCol
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.top: parent.top
        anchors.margins: 14 * host.s
        spacing: 10 * host.s

        Text {
            text: "ENREGISTREMENT TERMINÉ · " + Math.floor(ScreenRec.elapsed / 60) + ":" + ("0" + (ScreenRec.elapsed % 60)).slice(-2)
            color: Theme.faint
            font.family: Theme.font
            font.pixelSize: 10 * host.s
            font.weight: Font.DemiBold
            font.letterSpacing: 0.6 * host.s
        }
        Rectangle {
            width: parent.width
            height: 32 * host.s
            radius: 8 * host.s
            color: Theme.frameBg
            border.width: 1
            border.color: recNameInput.activeFocus ? Qt.alpha(Theme.vermLit, 0.6) : Theme.frameBorder
            TextInput {
                id: recNameInput
                anchors.fill: parent
                anchors.leftMargin: 10 * host.s
                anchors.rightMargin: 10 * host.s
                verticalAlignment: TextInput.AlignVCenter
                clip: true
                color: Theme.cream
                selectionColor: Qt.alpha(Theme.vermLit, 0.4)
                font.family: Theme.font
                font.pixelSize: 12 * host.s
                Keys.onReturnPressed: ScreenRec.renameLast(text)
                Keys.onEnterPressed: ScreenRec.renameLast(text)
                Keys.onEscapePressed: ScreenRec.skipRename()
                Text {
                    anchors.verticalCenter: parent.verticalCenter
                    visible: parent.text.length === 0
                    text: {
                        var f = ScreenRec.renamePending;
                        return f.substring(f.lastIndexOf("/") + 1);
                    }
                    elide: Text.ElideMiddle
                    width: parent.width
                    color: Theme.faint
                    font: parent.font
                }
            }
        }
        Row {
            width: parent.width
            spacing: 8 * host.s
            Repeater {
                model: [["Garder ce nom", false], ["Renommer", true]]
                delegate: Rectangle {
                    required property var modelData
                    width: (parent.width - 8 * host.s) / 2
                    height: 28 * host.s
                    radius: height / 2
                    color: modelData[1] ? Qt.alpha(Theme.vermLit, rnArea.containsMouse ? 0.30 : 0.18)
                                        : (rnArea.containsMouse ? Theme.frameBg : "transparent")
                    border.width: 1
                    border.color: modelData[1] ? Qt.alpha(Theme.vermLit, 0.55) : Theme.frameBorder
                    Text {
                        anchors.centerIn: parent
                        text: modelData[0]
                        color: modelData[1] ? Theme.cream : Theme.subtle
                        font.family: Theme.font
                        font.pixelSize: 11 * host.s
                        font.weight: Font.DemiBold
                    }
                    MouseArea {
                        id: rnArea
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: parent.modelData[1] ? ScreenRec.renameLast(recNameInput.text) : ScreenRec.skipRename()
                    }
                }
            }
        }
        // Actions sur le clip, comme la carte d'aperçu d'une capture : boutons tonals ronds, la ligne du bas dit ce que fait celui qu'on survole.
        Row {
            id: recActions
            anchors.horizontalCenter: parent.horizontalCenter
            spacing: 8 * host.s
            Repeater {
                model: [
                    { icon: "play-s", tip: "Lire le clip", act: "play" },
                    { icon: "folder", tip: "Ouvrir le dossier", act: "folder" },
                    { icon: "clipboard", tip: "Copier le fichier", act: "copy" },
                    { icon: "image", tip: "Convertir en GIF", act: "gif" },
                    { icon: "trash", tip: "Mettre à la corbeille", act: "trash", bad: true }
                ]
                delegate: CardButton {
                    id: ab
                    required property var modelData
                    s: host.s
                    variant: "tonal"
                    icon: modelData.icon
                    iconTint: modelData.bad ? Theme.stateBad : Theme.vermLit
                    danger: !!modelData.bad
                    height: 34 * host.s
                    onClicked: {
                        var f = ScreenRec.renamePending;
                        if (ab.modelData.act === "play") ScreenRec.openFile(f);
                        else if (ab.modelData.act === "folder") ScreenRec.showInFolder(f);
                        else ScreenRec.clipAction(ab.modelData.act, f);
                    }
                    onHotChanged: recHint.text = hot ? modelData.tip : (recHint.text === modelData.tip ? "" : recHint.text)
                }
            }
        }
        Text {
            id: recHint
            width: parent.width
            horizontalAlignment: Text.AlignHCenter
            text: ""
            height: 13 * host.s
            color: Theme.faint
            font.family: Theme.font
            font.pixelSize: 10 * host.s
        }
    }
}

