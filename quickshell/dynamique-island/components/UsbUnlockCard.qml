import QtQuick
import "../Singletons"

/**
 * Déverrouillage d'une clé USB chiffrée (UsbKey) : la clé, sa phrase de passe, et combien de temps la retenir (une fois, cette session,
 * toujours ; Tab passe au suivant). S'ouvre seule quand une clé verrouillée est branchée. Entrée valide, Échap ferme.
 */
CardFrame {
    id: uc

    property string mode: "once"
    readonly property var modes: ["once", "session", "always"]

    dialog: true
    width: 300 * s
    height: col.implicitHeight + 28 * s

    function grab() { if (uc.shown) pw.grab(); }
    onShownChanged: grab()
    Connections {
        target: UsbKey
        // Le choix ne repart de « Une fois » qu'à la fermeture réelle de la demande (pas quand la carte change d'écran ou perd le focus).
        function onRequestedChanged() { if (!UsbKey.requested) uc.mode = "once"; }
        function onErrorChanged() { if (UsbKey.error.length) uc.grab(); }
    }
    Keys.onEscapePressed: UsbKey.dismiss()

    Column {
        id: col
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.top: parent.top
        anchors.topMargin: 15 * uc.s
        anchors.leftMargin: 5 * uc.s
        anchors.rightMargin: 5 * uc.s
        spacing: 8 * uc.s

        PageHead {
            s: uc.s
            title: "CLÉ USB CHIFFRÉE"
            action: "Annuler"
            onActed: UsbKey.dismiss()
        }

        Case {
            width: parent.width
            height: 46 * uc.s
            s: uc.s
            GlyphIcon {
                id: usb
                anchors.left: parent.left
                anchors.leftMargin: 14 * uc.s
                anchors.verticalCenter: parent.verticalCenter
                width: 16 * uc.s
                height: 16 * uc.s
                name: "usb"
                color: Theme.cream
                stroke: 1.9
            }
            Text {
                anchors.left: usb.right
                anchors.leftMargin: 11 * uc.s
                anchors.right: size.left
                anchors.rightMargin: 10 * uc.s
                anchors.verticalCenter: parent.verticalCenter
                elide: Text.ElideRight
                text: UsbKey.label || UsbKey.device
                color: Theme.cream
                font.family: Theme.font
                font.pixelSize: 13 * uc.s
                font.weight: Font.DemiBold
            }
            Text {
                id: size
                anchors.right: parent.right
                anchors.rightMargin: 14 * uc.s
                anchors.verticalCenter: parent.verticalCenter
                text: UsbKey.size
                color: Theme.subtle
                font.family: Theme.font
                font.pixelSize: 10.5 * uc.s
                font.weight: Font.Medium
            }
        }

        CaseSecret {
            id: pw
            width: parent.width
            s: uc.s
            placeholder: UsbKey.busy ? "Déverrouillage…" : "Phrase de passe"
            bad: UsbKey.error.length > 0 && text.length === 0
            ready: text.length > 0 && !UsbKey.busy
            input.enabled: !UsbKey.busy
            takesTab: true
            onTabbed: uc.mode = uc.modes[(uc.modes.indexOf(uc.mode) + 1) % 3]
            onAccepted: if (ready) UsbKey.unlock(text, uc.mode)
        }

        Row {
            width: parent.width
            spacing: 6 * uc.s
            Repeater {
                model: ["Une fois", "Cette session", "Toujours"]
                CaseChoix {
                    required property string modelData
                    required property int index
                    s: uc.s
                    width: (col.width - 12 * uc.s) / 3
                    height: 34 * uc.s
                    label: modelData
                    lit: uc.mode === uc.modes[index]
                    clickable: !UsbKey.busy
                    onClicked: { uc.mode = uc.modes[index]; pw.input.forceActiveFocus(); }
                }
            }
        }
        Text {
            readonly property bool failed: UsbKey.error.length > 0
            width: parent.width
            horizontalAlignment: Text.AlignHCenter
            wrapMode: Text.Wrap
            text: failed ? UsbKey.error
                : uc.mode === "always" ? "Déverrouillée toute seule à chaque branchement"
                : uc.mode === "session" ? "Déverrouillée toute seule jusqu'à la fin de la session"
                : "Phrase demandée à chaque branchement"
            color: failed ? Theme.stateBad : Theme.subtle
            font.family: Theme.font
            font.pixelSize: 10.5 * uc.s
            font.weight: Font.Medium
        }
    }
}
