import QtQuick
import "../Singletons"

/**
 * Groupe de la fenêtre Réglages : un petit titre en capitales au-dessus d'une
 * carte arrondie qui porte les lignes (SettingsRow, comme dans l'île). Les
 * enfants vont dans la colonne de la carte.
 *
 * Menu dépliant : clic sur le titre = plier/déplier. `folded: true` le fait
 * démarrer plié (groupes secondaires, pour ne pas surcharger la page). La
 * note ne s'affiche que groupe ouvert.
 */
Column {
    id: grp

    property string title: ""
    property string note: ""
    property bool folded: false
    /** Groupe rare : placé en bas de la page, replié, sous le séparateur « Plus de réglages ». */
    property bool adv: false
    /** Premier groupe rare visible de la page : c'est lui qui porte le séparateur. */
    readonly property bool leadsMore: {
        if (!grp.adv || !grp.parent) return false;
        var kids = grp.parent.children;
        for (var i = 0; i < kids.length; i++) {
            if (kids[i] === grp) return true;
            if (kids[i].adv === true && kids[i].visible) return false;
        }
        return false;
    }
    /** Groupe indisponible dans le style actuel : grisé et inerte, `disabledHint` explique pourquoi (sous le titre). */
    property bool disabled: false
    property string disabledHint: ""
    default property alias rows: body.data

    /** Clé de mémorisation du pliage : page + titre. */
    readonly property string foldKey: Ui.section + "/" + grp.title
    property bool restored: false
    readonly property bool hasStored: Ui.folds[grp.foldKey] !== undefined
    Component.onCompleted: {
        if (grp.adv) grp.folded = true;
        if (grp.title.length > 0)
            grp.folded = Ui.foldOf(grp.foldKey, grp.folded);
        grp.restored = true;
    }
    onFoldedChanged: if (grp.restored && grp.title.length > 0) Ui.setFold(grp.foldKey, grp.folded)

    width: parent ? parent.width : 0
    spacing: Ui.groupGap

    Item {
        visible: grp.leadsMore
        width: grp.width
        height: 26

        Text {
            id: moreLabel
            anchors.left: parent.left
            anchors.leftMargin: Ui.material ? 12 : 6
            anchors.bottom: parent.bottom
            anchors.bottomMargin: 2
            text: "PLUS DE RÉGLAGES"
            color: Ui.faintText
            font.family: Theme.fontUi
            font.pixelSize: 9
            font.weight: Font.DemiBold
            font.letterSpacing: 1.3
        }
        Rectangle {
            anchors.left: moreLabel.right
            anchors.leftMargin: 10
            anchors.right: parent.right
            anchors.verticalCenter: moreLabel.verticalCenter
            height: 1
            color: Ui.cardRim
        }
    }

    Item {
        visible: grp.title.length > 0
        width: grp.width
        height: Ui.material ? 24 : 18

        Text {
            id: head
            anchors.left: parent.left
            anchors.leftMargin: Ui.material ? 12 : 6
            anchors.verticalCenter: parent.verticalCenter
            text: Ui.material ? grp.title : grp.title.toUpperCase()
            color: headArea.containsMouse ? Theme.cream : (Ui.material ? Qt.alpha(Ui.accent, 0.95) : Theme.subtle)
            font.family: Theme.fontUi
            font.pixelSize: Ui.material ? 12.5 : 10
            font.weight: Ui.material ? Font.Medium : Font.DemiBold
            font.letterSpacing: Ui.material ? 0.1 : 1.4
            Behavior on color { ColorAnimation { duration: Motion.fast } }
        }
        GlyphIcon {
            anchors.left: head.right
            anchors.leftMargin: 6
            anchors.verticalCenter: parent.verticalCenter
            width: 11
            height: 11
            name: "chevron-down"
            color: head.color
            stroke: 2
            rotation: grp.folded ? -90 : 0
            Behavior on rotation { NumberAnimation { duration: Motion.standard; easing.type: Easing.OutBack } }
        }
        MouseArea {
            id: headArea
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: grp.folded = !grp.folded
        }
    }

    Rectangle {
        width: grp.width
        height: grp.folded ? 0 : body.implicitHeight + (Ui.material ? 20 : 12)
        visible: height > 0.5
        clip: true
        radius: Ui.rGroup
        color: Ui.material ? Ui.setCard : "transparent"
        gradient: Ui.material ? null : cardGlass
        border.width: Ui.material ? 0 : 1
        border.color: Ui.cardRim
        opacity: grp.folded ? 0 : (grp.disabled ? 0.4 : 1)
        Gradient {
            id: cardGlass
            GradientStop { position: 0; color: Ui.card }
            GradientStop { position: 1; color: Ui.cardBotFill }
        }
        GlassRim { radius: parent.radius; strength: 0.8 }
        Behavior on opacity { NumberAnimation { duration: Motion.fast } }
        MouseArea {
            anchors.fill: parent
            z: 60
            enabled: grp.disabled
            hoverEnabled: grp.disabled
            acceptedButtons: Qt.AllButtons
            }
        Behavior on height { NumberAnimation { duration: Motion.standard; easing.type: Easing.OutCubic } }

        Column {
            id: body
            x: Ui.material ? 8 : 6
            y: Ui.material ? 10 : 6
            width: parent.width - (Ui.material ? 16 : 12)
            spacing: 0
        }
    }

    Text {
        visible: (grp.note.length > 0 || (grp.disabled && grp.disabledHint.length > 0)) && !grp.folded
        width: grp.width
        leftPadding: 4
        rightPadding: 4
        text: grp.disabled && grp.disabledHint.length > 0 ? grp.disabledHint : grp.note
        color: Theme.subtle
        font.family: Theme.fontUi
        font.pixelSize: 11
        wrapMode: Text.WordWrap
        lineHeight: 1.2
    }
}
