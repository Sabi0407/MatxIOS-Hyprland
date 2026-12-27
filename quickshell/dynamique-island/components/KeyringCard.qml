import QtQuick
import "../Singletons"

/**
 * Trousseau GNOME (gnome-keyring) dans l'île, à la place de la fenêtre GTK : ce qui est demandé, le mot de passe (deux fois s'il est
 * nouveau), le choix que le trousseau propose (« Déverrouiller automatiquement… ») ; sans mot de passe, une simple confirmation.
 * Entrée valide, Échap annule.
 */
CardFrame {
    id: kc

    property bool choice: false
    readonly property bool isPassword: Keyring.kind === "password"
    readonly property bool needConfirm: isPassword && Keyring.passwordNew
    readonly property bool mismatch: needConfirm && pw2.text.length > 0 && pw2.text !== pw.text
    readonly property bool ready: !isPassword || (pw.text.length > 0 && (!needConfirm || pw2.text === pw.text))

    dialog: true
    width: 320 * s
    height: col.implicitHeight + 28 * s

    function grab() {
        if (!kc.shown) return;
        kc.choice = Keyring.choiceChosen;
        pw2.text = "";
        pw.grab();
        if (!kc.isPassword) kc.forceActiveFocus();
    }
    onShownChanged: grab()
    Connections { target: Keyring; function onIdChanged() { kc.grab(); } }

    function send() {
        if (!kc.ready) return;
        if (kc.isPassword) Keyring.submit(pw.text, kc.choice);
        else Keyring.confirm(true, kc.choice);
    }
    Keys.onReturnPressed: kc.send()
    Keys.onEnterPressed: kc.send()
    Keys.onEscapePressed: if (!Keyring.passive) Keyring.cancel()

    component Phrase: Text {
        visible: text.length > 0
        width: parent.width
        wrapMode: Text.WordWrap
        maximumLineCount: 4
        elide: Text.ElideRight
        color: Theme.subtle
        font.family: Theme.font
        font.pixelSize: 10.5 * kc.s
        font.weight: Font.Medium
    }

    Column {
        id: col
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.top: parent.top
        anchors.topMargin: 15 * kc.s
        anchors.leftMargin: 5 * kc.s
        anchors.rightMargin: 5 * kc.s
        spacing: 8 * kc.s

        PageHead {
            s: kc.s
            title: "TROUSSEAU"
            action: "Annuler"
            onActed: Keyring.cancel()
        }

        Case {
            visible: (Keyring.title + Keyring.message + Keyring.description + Keyring.warning).length > 0
            width: parent.width
            height: said.implicitHeight + 22 * kc.s
            s: kc.s
            Column {
                id: said
                anchors.left: parent.left
                anchors.leftMargin: 14 * kc.s
                anchors.right: parent.right
                anchors.rightMargin: 14 * kc.s
                anchors.verticalCenter: parent.verticalCenter
                spacing: 3 * kc.s
                Phrase { text: Keyring.title || Keyring.message; color: Theme.cream; font.pixelSize: 13 * kc.s; font.weight: Font.DemiBold }
                Phrase { text: Keyring.title.length && Keyring.message !== Keyring.title ? Keyring.message : "" }
                Phrase { text: Keyring.description }
                Phrase { text: Keyring.warning; color: Theme.stateBad }
            }
        }

        CaseSecret {
            id: pw
            visible: kc.isPassword
            width: parent.width
            s: kc.s
            placeholder: kc.needConfirm ? "Nouveau mot de passe" : "Mot de passe"
            sendable: !kc.needConfirm
            takesTab: kc.needConfirm
            onTabbed: pw2.input.forceActiveFocus()
            onAccepted: kc.needConfirm ? pw2.input.forceActiveFocus() : kc.send()
        }
        CaseChamp {
            id: pw2
            visible: kc.needConfirm
            width: parent.width
            height: 36 * kc.s
            s: kc.s
            secret: pw.secret
            bad: kc.mismatch
            placeholder: "Le même mot de passe"
            onAccepted: kc.send()
        }
        Phrase {
            text: kc.mismatch ? "Les mots de passe ne correspondent pas" : ""
            horizontalAlignment: Text.AlignHCenter
            color: Theme.stateBad
        }

        Case {
            visible: Keyring.choiceLabel.length > 0
            width: parent.width
            height: Math.max(36 * kc.s, choiceText.implicitHeight + 16 * kc.s)
            radius: 14 * kc.s
            s: kc.s
            lit: kc.choice
            clickable: true
            onClicked: { kc.choice = !kc.choice; if (kc.isPassword) pw.input.forceActiveFocus(); }
            Phrase {
                id: choiceText
                anchors.left: parent.left
                anchors.leftMargin: 14 * kc.s
                anchors.right: tick.left
                anchors.rightMargin: 10 * kc.s
                anchors.verticalCenter: parent.verticalCenter
                width: undefined
                text: Keyring.choiceLabel
                color: Theme.cream
            }
            GlyphIcon {
                id: tick
                anchors.right: parent.right
                anchors.rightMargin: 14 * kc.s
                anchors.verticalCenter: parent.verticalCenter
                width: 13 * kc.s
                height: 13 * kc.s
                opacity: kc.choice ? 1 : 0.25
                name: "check"
                color: Theme.cream
                stroke: 2.2
            }
        }

        Row {
            visible: !kc.isPassword || kc.needConfirm
            width: parent.width
            spacing: 6 * kc.s
            CaseChoix {
                s: kc.s
                width: (parent.width - parent.spacing) / 2
                height: 36 * kc.s
                label: Keyring.cancelLabel.length && Keyring.cancelLabel !== "Cancel" ? Keyring.cancelLabel : "Annuler"
                onClicked: Keyring.cancel()
            }
            CaseChoix {
                s: kc.s
                width: (parent.width - parent.spacing) / 2
                height: 36 * kc.s
                opacity: kc.ready ? 1 : 0.4
                clickable: kc.ready
                lit: true
                label: Keyring.continueLabel.length && Keyring.continueLabel !== "Continue" ? Keyring.continueLabel : "Continuer"
                onClicked: kc.send()
            }
        }
    }
}
