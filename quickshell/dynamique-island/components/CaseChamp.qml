import QtQuick
import QtQuick.Controls
import "../Singletons"

/** Champ de saisie posé dans une case. Ce qu'on met dedans (œil, Entrée…) se range à droite. */
Rectangle {
    id: box

    property real s: 1
    property alias input: field
    property alias text: field.text
    property alias placeholder: field.placeholderText
    /** Mot de passe : la saisie est masquée. */
    property bool secret: false
    /** Saisie refusée : champ en rouge. */
    property bool bad: false
    /** Tab ne quitte pas le champ : signal `tabbed()`. */
    property bool takesTab: false
    signal tabbed()
    default property alias extra: slot.data
    signal accepted()
    signal edited()

    height: 34 * s
    radius: 10 * s
    color: bad ? Qt.alpha(Theme.stateBad, 0.16) : Ui.field
    border.width: Ui.flat ? 0 : 1
    border.color: bad ? Qt.alpha(Theme.stateBad, 0.7) : field.activeFocus ? Ui.tileOnEdge : Ui.tileEdge

    TextField {
        id: field
        anchors.left: parent.left
        anchors.leftMargin: 12 * box.s
        anchors.right: slot.left
        anchors.rightMargin: 8 * box.s
        anchors.verticalCenter: parent.verticalCenter
        background: null
        padding: 0
        verticalAlignment: TextInput.AlignVCenter
        color: Theme.cream
        font.family: Theme.font
        font.pixelSize: 11.5 * box.s
        echoMode: box.secret ? TextInput.Password : TextInput.Normal
        placeholderTextColor: Theme.subtle
        selectByMouse: true
        selectionColor: Theme.verm
        passwordCharacter: "•"
        Keys.onTabPressed: (e) => { if (box.takesTab) box.tabbed(); else e.accepted = false; }
        onTextEdited: box.edited()
        // Entrée s'arrête ici : avec onAccepted, le champ la laisse remonter à la carte, qui validait une seconde fois (PIN envoyé vide).
        Keys.onReturnPressed: (e) => { if (!e.isAutoRepeat) box.accepted(); }
        Keys.onEnterPressed: (e) => { if (!e.isAutoRepeat) box.accepted(); }
    }
    Row {
        id: slot
        anchors.right: parent.right
        anchors.rightMargin: 12 * box.s
        anchors.verticalCenter: parent.verticalCenter
        spacing: 10 * box.s
    }
}
