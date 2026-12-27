import QtQuick
import "../Singletons"

/**
 * Groupe de la fenêtre Réglages : un petit titre au-dessus d'une carte arrondie qui porte les lignes (SettingsRow).
 * Les enfants vont dans la colonne de la carte. Façon GNOME (26/12/2026) : plus de repli ; un groupe rare (`adv`)
 * ne paraît que dans la sous-page « Plus de réglages » de son onglet (règle Ui.reglagesAdv, posée par ReglagesPanel).
 * La page règle `shown` (pas `visible`, qui y ajoute la règle des groupes rares).
 */
Column {
    id: grp

    property string title: ""
    property string note: ""
    /** Groupe rare : seulement dans la sous-page « Plus de réglages » (et dans les autres sous-pages de la page). */
    property bool adv: false
    /** Visibilité voulue par la page (onglet, style…). */
    property bool shown: true
    /** Groupe indisponible dans le style actuel : grisé et inerte, `disabledHint` explique pourquoi (sous la carte). */
    property bool disabled: false
    property string disabledHint: ""
    default property alias rows: body.data

    visible: grp.shown && (grp.adv ? Ui.reglagesAdv !== "hide" : Ui.reglagesAdv !== "only")
    width: parent ? parent.width : 0
    spacing: Ui.groupGap

    Text {
        visible: grp.title.length > 0
        width: grp.width
        leftPadding: Ui.material ? 12 : 6
        text: Ui.material ? grp.title : grp.title.toUpperCase()
        color: Ui.material ? Qt.alpha(Ui.accent, 0.95) : Theme.subtle
        font.family: Theme.fontUi
        font.pixelSize: Ui.material ? 13 : 11
        font.weight: Ui.material ? Font.Medium : Font.DemiBold
        font.letterSpacing: Ui.material ? 0.1 : 1.4
    }

    Rectangle {
        width: grp.width
        height: body.implicitHeight + (Ui.material ? 20 : 12)
        radius: Ui.rGroup
        color: Ui.material ? Ui.setCard : "transparent"
        gradient: Ui.material ? null : cardGlass
        border.width: Ui.material ? 0 : 1
        border.color: Ui.cardRim
        opacity: grp.disabled ? 0.4 : 1
        Gradient {
            id: cardGlass
            GradientStop { position: 0; color: Ui.card }
            GradientStop { position: 1; color: Ui.cardBotFill }
        }
        GlassRim { radius: parent.radius; strength: 0.8 }
        MouseArea {
            anchors.fill: parent
            z: 60
            enabled: grp.disabled
            hoverEnabled: grp.disabled
            acceptedButtons: Qt.AllButtons
        }

        Column {
            id: body
            x: Ui.material ? 8 : 6
            y: Ui.material ? 10 : 6
            width: parent.width - (Ui.material ? 16 : 12)
            spacing: 0
        }
    }

    Text {
        visible: grp.note.length > 0 || (grp.disabled && grp.disabledHint.length > 0)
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
