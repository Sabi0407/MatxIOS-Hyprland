import QtQuick
import QtQuick.Controls
import "../Singletons"

/** Menu déroulant de la fenêtre Réglages (à la place des boutons et pastilles
 *  quand il y a plus de trois choix) : le bouton montre le choix actuel, un clic
 *  ouvre la liste. Même interface que SettingsSeg : `options` = liste de
 *  { label, value }, `value` = valeur courante, signal `picked(value)`. */
Rectangle {
    id: sel

    property real s: 1
    property var options: []
    property var value
    /** Texte affiché quand `value` ne correspond à aucun choix. */
    property string placeholder: "—"
    signal picked(var value)


    readonly property int curIndex: {
        for (var i = 0; i < options.length; i++)
            if (String(options[i].value) === String(sel.value))
                return i;
        return -1;
    }
    readonly property string curLabel: curIndex >= 0 ? options[curIndex].label : sel.placeholder

    implicitWidth: Math.max(112, row.implicitWidth + 28)
    implicitHeight: 28
    width: implicitWidth
    height: implicitHeight
    radius: height / 2
    color: pop.opened ? Qt.alpha(Theme.vermLit, 0.14)
        : (Ui.material ? (area.containsMouse ? Ui.tonalHover : Ui.tonal) : (area.containsMouse ? Theme.frameBg : "transparent"))
    border.width: Ui.material && !pop.opened ? 0 : 1
    border.color: pop.opened ? Qt.alpha(Theme.vermLit, 0.5) : "transparent"
    Behavior on color { ColorAnimation { duration: Motion.fast } }

    Row {
        id: row
        anchors.centerIn: parent
        spacing: 8
        Text {
            anchors.verticalCenter: parent.verticalCenter
            text: sel.curLabel
            color: Theme.cream
            font.family: Theme.fontUi
            font.pixelSize: 11
            font.weight: Font.DemiBold
        }
        GlyphIcon {
            anchors.verticalCenter: parent.verticalCenter
            width: 11
            height: 11
            name: "chevron-down"
            color: Theme.subtle
            stroke: 2
            rotation: pop.opened ? 180 : 0
            Behavior on rotation { NumberAnimation { duration: Motion.fast; easing.type: Easing.OutCubic } }
        }
    }

    MouseArea {
        id: area
        anchors.fill: parent
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        onClicked: pop.opened ? pop.close() : pop.open()
    }

    Popup {
        id: pop
        parent: sel
        x: sel.width - width
        y: sel.height + 6
        padding: 5
        closePolicy: Popup.CloseOnEscape | Popup.CloseOnPressOutside
        width: Math.max(sel.width, 150)
        enter: Transition {
            NumberAnimation { property: "opacity"; from: 0; to: 1; duration: Motion.fast }
            NumberAnimation { property: "scale"; from: 0.94; to: 1; duration: Motion.fast; easing.type: Easing.OutCubic }
        }
        exit: Transition {
            NumberAnimation { property: "opacity"; from: 1; to: 0; duration: Motion.ms(80) }
            NumberAnimation { property: "scale"; from: 1; to: 0.96; duration: Motion.ms(80) }
        }
        background: Rectangle {
            radius: 12
            color: Ui.popup
            border.width: 1
            border.color: "transparent"
        }
        contentItem: ListView {
            implicitHeight: Math.min(contentHeight, 264)
            clip: true
            model: sel.options
            boundsBehavior: Flickable.StopAtBounds
            delegate: Rectangle {
                id: item
                required property var modelData
                required property int index
                readonly property bool current: index === sel.curIndex
                width: ListView.view.width
                height: 28
                radius: 8
                color: current ? Qt.alpha(Theme.vermLit, 0.16) : (itemArea.containsMouse ? Theme.frameBg : "transparent")
                Text {
                    anchors.left: parent.left
                    anchors.leftMargin: 10
                    anchors.verticalCenter: parent.verticalCenter
                    text: item.modelData.label
                    color: item.current ? Theme.vermLit : Theme.cream
                    font.family: Theme.fontUi
                    font.pixelSize: 11
                    font.weight: item.current ? Font.DemiBold : Font.Normal
                }
                GlyphIcon {
                    visible: item.current
                    anchors.right: parent.right
                    anchors.rightMargin: 10
                    anchors.verticalCenter: parent.verticalCenter
                    width: 12
                    height: 12
                    name: "check"
                    color: Theme.vermLit
                    stroke: 2.2
                }
                MouseArea {
                    id: itemArea
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: { sel.picked(item.modelData.value); pop.close(); }
                }
            }
        }
    }
}
