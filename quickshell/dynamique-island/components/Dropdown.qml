pragma ComponentBehavior: Bound

import QtQuick
import "../Singletons"

/**
 * Petit menu déroulant posé dans un titre de page (ajustement des fonds d'écran) : le choix en cours et un chevron ; ouvert, une carte
 * sous lui, le choix en accent. `options` : [{ label, value }] ; `picked(value)` quand on choisit. La page gère l'ouverture
 * (`chipClicked`, `open`), le clavier (`moveSel`, `pickSel`) et le clic à côté.
 */
Item {
    id: root

    required property var options
    property string value: ""
    property string title: ""
    property string desc: ""
    property bool open: false
    property real s: 1

    signal picked(string value)
    signal chipClicked()

    readonly property int curIndex: {
        for (var i = 0; i < options.length; i++)
            if (String(options[i].value) === String(root.value))
                return i;
        return -1;
    }
    property int selIndex: Math.max(0, curIndex)
    onOpenChanged: if (root.open) root.selIndex = Math.max(0, root.curIndex)

    function moveSel(dir) {
        root.selIndex = Math.max(0, Math.min(options.length - 1, root.selIndex + dir));
    }
    function pickSel() {
        if (options[selIndex] !== undefined)
            pickValue(options[selIndex].value);
    }
    function pickValue(v) {
        root.picked(v);
        root.open = false;
    }

    width: chip.implicitWidth
    height: 16 * s

    Row {
        id: chip
        anchors.verticalCenter: parent.verticalCenter
        spacing: 4 * root.s
        Text {
            anchors.verticalCenter: parent.verticalCenter
            text: root.curIndex >= 0 ? root.options[root.curIndex].label : ""
            color: root.open || chipArea.containsMouse ? Theme.cream : Theme.subtle
            font.family: Theme.font
            font.pixelSize: 10.5 * root.s
            font.weight: Font.Medium
            Behavior on color { ColorAnimation { duration: Motion.fast } }
        }
        GlyphIcon {
            anchors.verticalCenter: parent.verticalCenter
            width: 9 * root.s
            height: 9 * root.s
            name: root.open ? "chevron-up" : "chevron-down"
            color: root.open || chipArea.containsMouse ? Theme.cream : Theme.subtle
            stroke: 2
        }
    }
    MouseArea {
        id: chipArea
        anchors.fill: parent
        anchors.margins: -6 * root.s
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        onClicked: root.chipClicked()
    }
    Tooltip {
        s: root.s
        placement: "below"
        align: "right"
        title: root.title
        desc: root.desc
        show: chipArea.containsMouse && !root.open
    }

    Rectangle {
        visible: root.open
        z: 60
        anchors.top: parent.bottom
        anchors.topMargin: 8 * root.s
        anchors.right: parent.right
        width: 112 * root.s
        height: list.implicitHeight + 10 * root.s
        radius: 14 * root.s
        // Opaque : la carte passe devant les images.
        color: Ui.material ? Ui.elev(3) : Theme.cardTop
        border.width: Ui.flat ? 0 : 1
        border.color: Ui.tileEdge

        // Un clic entre deux lignes ne traverse pas la carte.
        MouseArea { anchors.fill: parent }
        Column {
            id: list
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.top: parent.top
            anchors.margins: 5 * root.s
            spacing: 2 * root.s

            Repeater {
                model: root.options

                Rectangle {
                    id: row
                    required property int index
                    required property var modelData
                    readonly property bool current: String(modelData.value) === String(root.value)

                    width: list.width
                    height: 26 * root.s
                    radius: 10 * root.s
                    color: row.current ? Ui.tileOnHover : (row.index === root.selIndex ? Ui.tileOffHover : "transparent")
                    Behavior on color { ColorAnimation { duration: Motion.fast } }

                    Text {
                        anchors.left: parent.left
                        anchors.leftMargin: 10 * root.s
                        anchors.verticalCenter: parent.verticalCenter
                        text: row.modelData.label
                        color: Theme.cream
                        font.family: Theme.font
                        font.pixelSize: 11 * root.s
                        font.weight: row.current ? Font.DemiBold : Font.Medium
                    }
                    MouseArea {
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onEntered: root.selIndex = row.index
                        onClicked: root.pickValue(row.modelData.value)
                    }
                }
            }
        }
    }
}
