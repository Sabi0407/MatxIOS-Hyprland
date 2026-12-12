import QtQuick
import "../Singletons"

/**
 * Ligne des cartes du centre de l'île (Sauvegardes, Tâches, Alertes, Téléchargements, Synchro) : icône, titre,
 * sous-titre faible, valeur à droite ; cliquable si `clickable` (survol surligné).
 */
Item {
    id: row

    property real s: 1
    property string glyph: ""
    property string title: ""
    property string sub: ""
    property string value: ""
    property color valueColor: Theme.subtle
    property color titleColor: Theme.cream
    property bool clickable: false
    /** Petite croix à droite (suppression de la ligne) : signal `closeClicked`. */
    property bool closable: false
    signal clicked()
    signal closeClicked()

    width: parent ? parent.width : 0
    height: Math.max(34 * row.s, txt.implicitHeight + 14 * row.s)

    Rectangle {
        anchors.fill: parent
        anchors.leftMargin: 4 * row.s
        anchors.rightMargin: 4 * row.s
        radius: 8 * row.s
        color: Theme.frameBg
        visible: row.clickable && ma.containsMouse
    }

    GlyphIcon {
        visible: row.glyph.length > 0
        x: 12 * row.s
        anchors.verticalCenter: parent.verticalCenter
        width: 15 * row.s
        height: 15 * row.s
        name: row.glyph
        color: Theme.iconDim
        stroke: 1.8
    }

    Column {
        id: txt
        anchors.left: parent.left
        anchors.leftMargin: (row.glyph.length > 0 ? 36 : 14) * row.s
        anchors.right: valueText.visible ? valueText.left : (closeBtn.visible ? closeBtn.left : parent.right)
        anchors.rightMargin: valueText.visible || closeBtn.visible ? 10 * row.s : 14 * row.s
        anchors.verticalCenter: parent.verticalCenter
        spacing: 2 * row.s

        Text {
            width: parent.width
            text: row.title
            color: row.titleColor
            elide: Text.ElideRight
            font.family: Theme.font
            font.pixelSize: 11.5 * row.s
            font.weight: Font.Medium
        }
        Text {
            visible: row.sub.length > 0
            width: parent.width
            text: row.sub
            color: Theme.faint
            elide: Text.ElideRight
            font.family: Theme.font
            font.pixelSize: 9.5 * row.s
        }
    }

    Text {
        id: valueText
        visible: row.value.length > 0
        anchors.right: closeBtn.visible ? closeBtn.left : parent.right
        anchors.rightMargin: closeBtn.visible ? 6 * row.s : 14 * row.s
        anchors.verticalCenter: parent.verticalCenter
        text: row.value
        color: row.valueColor
        font.family: Theme.font
        font.pixelSize: 11 * row.s
        font.weight: Font.DemiBold
    }

    Item {
        id: closeBtn
        visible: row.closable
        anchors.right: parent.right
        anchors.rightMargin: 8 * row.s
        anchors.verticalCenter: parent.verticalCenter
        width: 22 * row.s
        height: 22 * row.s
        z: 5
        GlyphIcon {
            anchors.centerIn: parent
            width: 11 * row.s
            height: width
            name: "close"
            color: xa.containsMouse ? Theme.vermLit : Theme.iconDim
            stroke: 2
        }
        MouseArea {
            id: xa
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: row.closeClicked()
        }
    }

    MouseArea {
        id: ma
        anchors.fill: parent
        hoverEnabled: true
        enabled: row.clickable
        cursorShape: row.clickable ? Qt.PointingHandCursor : Qt.ArrowCursor
        onClicked: row.clicked()
    }
}
