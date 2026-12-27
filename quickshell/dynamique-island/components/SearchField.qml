import QtQuick
import QtQuick.Controls
import "../Singletons"

/** Champ de recherche de l'île (lanceur, presse-papiers, raccourcis, fonds d'écran) : une case, comme celles de Super+Y. Ce qu'on met dedans se range à droite. */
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
    readonly property alias input: field
    property alias text: field.text
    default property alias rightContent: rightSlot.data

    signal moved(int delta)
    signal accepted()
    signal dismissed()
    signal keyPressed(var event)
    signal keyReleased(var event)

    height: 38 * s

    Rectangle {
        anchors.fill: parent
        radius: Math.min(14 * root.s, height / 2)
        color: Ui.tileOff
        border.width: Ui.flat ? 0 : 1
        border.color: Ui.tileEdge
    }

    TextField {
        id: field
        anchors.left: parent.left
        anchors.leftMargin: 14 * root.s
        anchors.right: counter.left
        anchors.rightMargin: 10 * root.s
        anchors.verticalCenter: parent.verticalCenter
        background: null
        padding: 0
        verticalAlignment: TextInput.AlignVCenter
        color: Theme.cream
        font.family: Theme.font
        font.pixelSize: 12.5 * root.s
        // Pas de texte indicatif dans le champ (retiré à la demande) ; `root.placeholder` reste accepté par les appelants.
        placeholderText: root.showPlaceholder ? root.placeholder : ""
        placeholderTextColor: Theme.subtle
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
        color: Theme.subtle
        font.family: Theme.font
        font.pixelSize: 10.5 * root.s
        font.weight: Font.Medium
        font.features: { "tnum": 1 }
    }

    Item {
        id: rightSlot
        anchors.verticalCenter: parent.verticalCenter
        anchors.right: parent.right
        anchors.rightMargin: 12 * root.s
        width: childrenRect.width
        height: parent.height
    }
}
