pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Io
import "../Singletons"
import "../components"

/**
 * 鍵 RACCOURCIS (centre de l'île) : aide-mémoire de tous les raccourcis Hyprland, avec recherche (touche, action ou
 * rubrique). Lu à chaque ouverture dans ta config par hypr-keybinds-clean.py, donc toujours à jour.
 */
SettingsSurface {
    id: root

    backSurface: ""
    implicitHeight: content.implicitHeight + 6 * root.s

    property var binds: []
    property string query: ""
    readonly property var shown: {
        var q = root.query.trim().toLowerCase();
        if (!q.length)
            return root.binds;
        return root.binds.filter(function (b) {
            return (b.combo + " " + b.action + " " + b.section).toLowerCase().indexOf(q) >= 0;
        });
    }

    onActiveChanged: {
        if (active) {
            search.text = "";
            root.query = "";
            kb.running = true;
            Qt.callLater(function () { search.input.forceActiveFocus(); });
        }
    }

    Process {
        id: kb
        // La lecture complète prend ~6 s : résultat gardé dans ~/.cache et relu tant qu'aucun .lua de Hyprland n'est plus récent.
        command: ["sh", "-c",
            "c=\"$HOME/.cache/dynamique-island/keybinds.json\"; mkdir -p \"${c%/*}\"; "
            + "if [ -s \"$c\" ] && [ -z \"$(find \"$HOME/.config/hypr\" -name '*.lua' -newer \"$c\" -print -quit)\" ]; then cat \"$c\"; "
            + "else python3 -I \"$HOME/.config/Scripts/quickshell/hypr-keybinds-clean.py\" > \"$c.tmp\" && mv \"$c.tmp\" \"$c\" && cat \"$c\"; fi"]
        stdout: StdioCollector {
            onStreamFinished: { try { root.binds = JSON.parse(this.text); } catch (e) {} }
        }
    }

    Column {
        id: content
        anchors.top: parent.top
        anchors.left: parent.left
        anchors.right: parent.right
        spacing: 0

        SettingsHeader {
            s: root.s
            title: "RACCOURCIS"
            showBack: true
        }

        Item { width: 1; height: 6 * root.s }

        SearchField {
            id: search
            width: parent.width
            s: root.s
            placeholder: "Chercher une touche ou une action"
            counterText: root.shown.length + ""
            onTextChanged: root.query = text
            onDismissed: root.requestClose()
        }

        Item { width: 1; height: 6 * root.s }

        Text {
            visible: root.shown.length === 0
            width: parent.width
            horizontalAlignment: Text.AlignHCenter
            text: root.binds.length === 0 ? "Lecture des raccourcis…" : "Aucun raccourci trouvé"
            color: Theme.faint
            font.family: Theme.font
            font.pixelSize: 11 * root.s
            topPadding: 14 * root.s
            bottomPadding: 14 * root.s
        }

        Flickable {
            id: fl
            visible: root.shown.length > 0
            width: parent.width
            height: Math.min(list.implicitHeight, 330 * root.s)
            contentHeight: list.implicitHeight
            clip: true
            interactive: contentHeight > height
            boundsBehavior: Flickable.StopAtBounds

            Column {
                id: list
                width: fl.width

                Repeater {
                    model: root.shown

                    Item {
                        id: kr
                        required property var modelData
                        width: list.width
                        height: 28 * root.s

                        Text {
                            id: combo
                            x: 14 * root.s
                            anchors.verticalCenter: parent.verticalCenter
                            width: 150 * root.s
                            text: kr.modelData.combo
                            color: Theme.vermLit
                            elide: Text.ElideRight
                            font.family: Theme.font
                            font.pixelSize: 10.5 * root.s
                            font.weight: Font.DemiBold
                        }
                        Text {
                            anchors.left: combo.right
                            anchors.leftMargin: 8 * root.s
                            anchors.right: parent.right
                            anchors.rightMargin: 14 * root.s
                            anchors.verticalCenter: parent.verticalCenter
                            text: kr.modelData.action
                            color: Theme.cream
                            elide: Text.ElideRight
                            font.family: Theme.font
                            font.pixelSize: 10.5 * root.s
                        }
                    }
                }
            }
        }
    }
}
