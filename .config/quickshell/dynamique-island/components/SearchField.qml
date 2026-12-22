import QtQuick
import QtQuick.Controls
import "../Singletons"

Item {
    id: root

    property real s: 1
    property string placeholder: ""
    /** Affiche `placeholder` dans le champ vide (désactivé par défaut : retiré partout à la demande, réactivé au cas par cas). */
    property bool showPlaceholder: false
    property string counterText: ""

    /**
     * Map Left/Right to the moved() signal instead of text-cursor motion. For a
     * horizontal result strip the arrows should page the strip; without this the
     * field swallows them until the caret sits at a text boundary, so navigation
     * stalls mid-query.
     */
    property bool horizontalNav: false
    /** Capsule pleine, sans contour (lanceur). */
    property bool filled: false
    readonly property alias input: field
    property alias text: field.text
    default property alias rightContent: rightSlot.data

    signal moved(int delta)
    signal accepted()
    signal dismissed()
    signal keyPressed(var event)
    signal keyReleased(var event)

    // The root hugs the field's content height so the glyph, text, placeholder
    // and cursor all share one baseline, instead of each anchoring to a taller
    // box that drags them low. Heighting from the font metric keeps every
    // verticalCenter consistent with the typed text.
    readonly property real fieldLine: field.implicitHeight
    // Material : barre de recherche M3 (pilule pleine), donc plus haute que le champ nu.
    height: fieldLine + 2 + (Ui.material ? 16 * s : 0)

    // Barre de recherche Material : conteneur plein arrondi, contour d'accent au focus (la loupe a été retirée à la demande).
    Rectangle {
        visible: Ui.material
        anchors.fill: parent
        radius: height / 2
        color: root.filled ? Qt.alpha(Theme.cream, 0.11) : Ui.field
        border.width: field.activeFocus && !root.filled ? 2 : 0
        border.color: Theme.vermLit
        Behavior on border.width { NumberAnimation { duration: Motion.short2 } }
    }
    Item {
        id: lead
        anchors.verticalCenter: parent.verticalCenter
        anchors.left: parent.left
        anchors.leftMargin: Ui.material ? 16 * root.s : 0
        // Plus de loupe : `lead` ne sert plus que de marge à gauche du texte.
        width: 0
        height: 15 * root.s
    }

    TextField {
        id: field
        anchors.left: lead.right
        anchors.leftMargin: Ui.material ? 2 * root.s : 0
        anchors.right: counter.left
        anchors.rightMargin: 10 * root.s
        anchors.verticalCenter: parent.verticalCenter
        height: fieldLine
        background: null
        padding: 0
        verticalAlignment: TextInput.AlignVCenter
        color: Theme.cream
        font.family: Theme.font
        font.pixelSize: 12.5 * root.s
        // Pas de texte indicatif dans le champ (retiré à la demande) ; `root.placeholder` reste accepté par les appelants.
        placeholderText: root.showPlaceholder ? root.placeholder : ""
        placeholderTextColor: Theme.faint
        selectByMouse: true
        selectionColor: Theme.verm
        cursorDelegate: Item {
            width: 2 * root.s
            height: parent.height

            property bool blinkOn: true
            Timer {
                interval: 530
                repeat: true
                running: field.activeFocus
                onTriggered: parent.blinkOn = !parent.blinkOn
            }

            Rectangle {
                anchors.fill: parent
                color: Theme.vermLit
                opacity: parent.blinkOn ? 1 : 0
            }
        }
        Keys.onUpPressed: root.moved(-1)
        Keys.onDownPressed: root.moved(1)
        Keys.onReleased: (e) => root.keyReleased(e)
        Keys.onPressed: (e) => {
            root.keyPressed(e);
            if (e.accepted)
                return;
            if (root.horizontalNav && (e.key === Qt.Key_Left || e.key === Qt.Key_Right)) {
                root.moved(e.key === Qt.Key_Right ? 1 : -1);
                e.accepted = true;
            } else if (e.key === Qt.Key_Return || e.key === Qt.Key_Enter) {
                root.accepted();
                e.accepted = true;
            } else if (e.key === Qt.Key_Escape) {
                root.dismissed();
                e.accepted = true;
            }
        }
    }

    Text {
        id: counter
        anchors.verticalCenter: parent.verticalCenter
        anchors.right: rightSlot.left
        anchors.rightMargin: rightSlot.width > 0 ? 10 * root.s : 0
        text: root.counterText
        color: Theme.faint
        font.family: Theme.font
        font.pixelSize: 10.5 * root.s
        font.features: { "tnum": 1 }
    }

    Item {
        id: rightSlot
        anchors.verticalCenter: parent.verticalCenter
        anchors.right: parent.right
        anchors.rightMargin: Ui.material ? 14 * root.s : 0
        width: childrenRect.width
        height: parent.height
    }
}
