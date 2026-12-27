import QtQuick
import "../Singletons"

/**
 * Après un enregistrement : nommer le clip tout de suite (Entrée) ou garder le nom horodaté (Échap), puis le lire, le copier, en faire
 * un GIF… Le champ prend le clavier (voir keyboardFocus dans shell.qml, pill.recRenameOpen).
 */
CardFrame {
    id: rr

    /** L'île (Pill). */
    property var host: null
    readonly property string file: ScreenRec.renamePending
    /** Ce que fait le bouton survolé. */
    property string hint: ""

    s: host.s
    z: 10
    chrome: false
    shown: host.mode === "recrename"
    anchors.horizontalCenter: parent.horizontalCenter
    y: 0
    opacity: host.mode === "recrename" ? Math.pow(host.morphCloseness, 1.3) : 0
    visible: opacity > 0.01
    Behavior on opacity { NumberAnimation { duration: Motion.standard; easing.type: Motion.easeStandard } }
    width: 300 * s
    height: col.implicitHeight + 28 * s
    onVisibleChanged: if (visible && host.recRenameOpen) { name.text = ""; name.input.forceActiveFocus(); }
    Keys.onEscapePressed: ScreenRec.skipRename()

    function act(what) {
        if (what === "play") ScreenRec.openFile(rr.file);
        else if (what === "folder") ScreenRec.showInFolder(rr.file);
        else ScreenRec.clipAction(what, rr.file);
    }

    Column {
        id: col
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.top: parent.top
        anchors.topMargin: 15 * rr.s
        anchors.leftMargin: 5 * rr.s
        anchors.rightMargin: 5 * rr.s
        spacing: 8 * rr.s

        PageHead {
            s: rr.s
            title: "ENREGISTREMENT TERMINÉ"
            info: Math.floor(ScreenRec.elapsed / 60) + ":" + ("0" + (ScreenRec.elapsed % 60)).slice(-2)
        }
        CaseChamp {
            id: name
            width: parent.width
            height: 36 * rr.s
            s: rr.s
            placeholder: rr.file.substring(rr.file.lastIndexOf("/") + 1)
            onAccepted: ScreenRec.renameLast(text)
        }
        Row {
            width: parent.width
            spacing: 6 * rr.s
            CaseChoix {
                s: rr.s
                width: (parent.width - parent.spacing) / 2
                height: 36 * rr.s
                label: "Garder ce nom"
                onClicked: ScreenRec.skipRename()
            }
            CaseChoix {
                s: rr.s
                width: (parent.width - parent.spacing) / 2
                height: 36 * rr.s
                lit: true
                label: "Renommer"
                onClicked: ScreenRec.renameLast(name.text)
            }
        }
        Row {
            width: parent.width
            spacing: 6 * rr.s
            Repeater {
                model: [
                    { icon: "play-s", tip: "Lire le clip", act: "play" },
                    { icon: "folder", tip: "Ouvrir le dossier", act: "folder" },
                    { icon: "clipboard", tip: "Copier le fichier", act: "copy" },
                    { icon: "image", tip: "Convertir en GIF", act: "gif" },
                    { icon: "trash", tip: "Mettre à la corbeille", act: "trash" }
                ]
                Case {
                    id: tool
                    required property var modelData
                    s: rr.s
                    width: (col.width - 24 * rr.s) / 5
                    height: 36 * rr.s
                    radius: 14 * rr.s
                    clickable: true
                    onClicked: rr.act(modelData.act)
                    onHotChanged: rr.hint = hot ? modelData.tip : rr.hint === modelData.tip ? "" : rr.hint
                    GlyphIcon {
                        anchors.centerIn: parent
                        width: 15 * rr.s
                        height: 15 * rr.s
                        name: tool.modelData.icon
                        color: tool.modelData.act === "trash" && tool.hot ? Theme.stateBad : Theme.cream
                        stroke: 1.9
                    }
                }
            }
        }
        Text {
            width: parent.width
            horizontalAlignment: Text.AlignHCenter
            text: rr.hint || "Entrée pour renommer · Échap pour garder ce nom"
            color: Theme.subtle
            font.family: Theme.font
            font.pixelSize: 10.5 * rr.s
            font.weight: Font.Medium
        }
    }
}
