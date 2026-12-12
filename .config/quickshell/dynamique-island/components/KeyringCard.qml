import QtQuick
import QtQuick.Effects
import "../Singletons"

/**
 * Trousseau GNOME (gnome-keyring) dans l'île : remplace la fenêtre GTK « Déverrouiller le trousseau ».
 *   en-tête  : cadenas + titre + × (annuler) ;
 *   texte    : message, description, avertissement (en rouge) ;
 *   champs   : mot de passe (+ confirmation pour un nouveau mot de passe), œil, flèche ;
 *   case     : « Déverrouiller automatiquement… » quand le trousseau la propose ;
 *   confirmation (sans mot de passe) : deux boutons.
 * Même famille visuelle que AuthCard / UsbUnlockCard : suit le style de l'île (Material ou verre liquide).
 * Entrée valide, Échap annule.
 */
CardFrame {
    dialog: true
    id: kc

    property bool showPw: false
    property bool choice: false
    readonly property bool isPassword: Keyring.kind === "password"
    readonly property bool needConfirm: isPassword && Keyring.passwordNew
    readonly property bool mismatch: needConfirm && pw2.text.length > 0 && pw2.text !== pw.text
    readonly property bool ready: isPassword ? (pw.text.length > 0 && (!needConfirm || pw2.text === pw.text)) : true

    width: 320 * s
    height: col.implicitHeight + 24 * s


    function grab() {
        if (kc.shown) {
            pw.text = ""; pw2.text = "";
            kc.showPw = false;
            kc.choice = Keyring.choiceChosen;
            if (kc.isPassword) pw.forceActiveFocus(); else okBtn.forceActiveFocus();
        }
    }
    onShownChanged: grab()
    Connections { target: Keyring; function onIdChanged() { kc.grab(); } }

    function send() {
        if (!kc.ready) return;
        if (kc.isPassword) Keyring.submit(pw.text, kc.choice);
        else Keyring.confirm(true, kc.choice);
    }

    Column {
        id: col
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.top: parent.top
        anchors.topMargin: 12 * kc.s
        anchors.leftMargin: 16 * kc.s
        anchors.rightMargin: 12 * kc.s
        spacing: 10 * kc.s

        // ── En-tête
        Item {
            width: parent.width
            height: 20 * kc.s
            GlyphIcon {
                id: keyIcon
                anchors.verticalCenter: parent.verticalCenter
                width: 14 * kc.s; height: width
                name: "lock"
                color: Theme.vermLit
                stroke: 1.9
            }
            Text {
                anchors.left: keyIcon.right
                anchors.leftMargin: 8 * kc.s
                anchors.right: closeBtn.left
                anchors.rightMargin: 8 * kc.s
                anchors.verticalCenter: parent.verticalCenter
                elide: Text.ElideRight
                text: Keyring.title.length ? Keyring.title : "Trousseau"
                color: Theme.cream
                font.family: Theme.font
                font.pixelSize: 12.5 * kc.s
                font.weight: Font.DemiBold
            }
            Item {
                id: closeBtn
                anchors.right: parent.right
                anchors.verticalCenter: parent.verticalCenter
                width: 20 * kc.s; height: width
                GlyphIcon {
                    anchors.centerIn: parent
                    width: 10 * kc.s; height: width
                    name: "close"
                    color: closeArea.containsMouse ? Theme.cream : Theme.iconDim
                    stroke: 2
                }
                MouseArea {
                    id: closeArea
                    anchors.fill: parent
                    anchors.margins: -4 * kc.s
                    hoverEnabled: true
                    enabled: kc.shown
                    cursorShape: Qt.PointingHandCursor
                    onClicked: Keyring.cancel()
                }
            }
        }

        // ── Texte
        Text {
            visible: text.length > 0
            width: parent.width
            wrapMode: Text.WordWrap
            maximumLineCount: 3
            elide: Text.ElideRight
            text: Keyring.message
            color: Theme.cream
            font.family: Theme.font
            font.pixelSize: 11.5 * kc.s
        }
        Text {
            visible: text.length > 0
            width: parent.width
            wrapMode: Text.WordWrap
            maximumLineCount: 4
            elide: Text.ElideRight
            text: Keyring.description
            color: Theme.subtle
            font.family: Theme.font
            font.pixelSize: 10.5 * kc.s
        }
        Text {
            visible: text.length > 0
            width: parent.width
            wrapMode: Text.WordWrap
            maximumLineCount: 3
            elide: Text.ElideRight
            text: Keyring.warning
            color: Theme.stateBad
            font.family: Theme.font
            font.pixelSize: 10.5 * kc.s
        }

        // ── Mot de passe
        Rectangle {
            visible: kc.isPassword
            width: parent.width
            height: 34 * kc.s
            radius: height / 2
            color: Theme.frameBg
            border.width: 1
            border.color: pw.activeFocus ? Qt.alpha(Theme.vermLit, 0.6) : Theme.frameBorder
            Behavior on border.color { ColorAnimation { duration: Motion.fast } }

            TextInput {
                id: pw
                anchors.left: parent.left
                anchors.right: tools.left
                anchors.top: parent.top
                anchors.bottom: parent.bottom
                anchors.leftMargin: 14 * kc.s
                anchors.rightMargin: 6 * kc.s
                verticalAlignment: TextInput.AlignVCenter
                clip: true
                echoMode: kc.showPw ? TextInput.Normal : TextInput.Password
                passwordCharacter: "•"
                color: Theme.cream
                selectionColor: Qt.alpha(Theme.vermLit, 0.4)
                font.family: Theme.font
                font.pixelSize: 12.5 * kc.s
                Keys.onReturnPressed: kc.needConfirm ? pw2.forceActiveFocus() : kc.send()
                Keys.onEnterPressed: kc.needConfirm ? pw2.forceActiveFocus() : kc.send()
                Keys.onEscapePressed: if (!Keyring.passive) Keyring.cancel()
                Keys.onTabPressed: if (kc.needConfirm) pw2.forceActiveFocus()
                Text {
                    anchors.verticalCenter: parent.verticalCenter
                    visible: parent.text.length === 0
                    text: kc.needConfirm ? "Nouveau mot de passe" : "Mot de passe"
                    color: Theme.faint
                    font.family: Theme.font
                    font.pixelSize: 11.5 * kc.s
                }
            }

            Row {
                id: tools
                anchors.right: parent.right
                anchors.rightMargin: 4 * kc.s
                anchors.verticalCenter: parent.verticalCenter
                spacing: 4 * kc.s

                Item {
                    anchors.verticalCenter: parent.verticalCenter
                    width: 22 * kc.s; height: width
                    GlyphIcon {
                        anchors.centerIn: parent
                        width: 12 * kc.s; height: width
                        name: kc.showPw ? "eye-off" : "eye"
                        color: eyeArea.containsMouse ? Theme.cream : Theme.iconDim
                        stroke: 1.8
                    }
                    MouseArea {
                        id: eyeArea
                        anchors.fill: parent
                        hoverEnabled: true
                        enabled: kc.shown
                        cursorShape: Qt.PointingHandCursor
                        onClicked: { kc.showPw = !kc.showPw; pw.forceActiveFocus(); }
                    }
                }

                Rectangle {
                    visible: !kc.needConfirm
                    anchors.verticalCenter: parent.verticalCenter
                    width: 24 * kc.s; height: width
                    radius: width / 2
                    color: kc.ready ? Qt.alpha(Theme.vermLit, sendArea.containsMouse ? 0.34 : 0.2) : "transparent"
                    Behavior on color { ColorAnimation { duration: Motion.fast } }
                    GlyphIcon {
                        anchors.centerIn: parent
                        width: 11 * kc.s; height: width
                        name: "arrow-up"
                        rotation: 90
                        color: kc.ready ? Theme.cream : Theme.faint
                        stroke: 2
                    }
                    MouseArea {
                        id: sendArea
                        anchors.fill: parent
                        hoverEnabled: true
                        enabled: kc.shown
                        cursorShape: Qt.PointingHandCursor
                        onClicked: kc.send()
                    }
                }
            }
        }

        // ── Confirmation du nouveau mot de passe
        Rectangle {
            visible: kc.needConfirm
            width: parent.width
            height: 34 * kc.s
            radius: height / 2
            color: Theme.frameBg
            border.width: 1
            border.color: kc.mismatch ? Qt.alpha(Theme.stateBad, 0.7) : pw2.activeFocus ? Qt.alpha(Theme.vermLit, 0.6) : Theme.frameBorder
            TextInput {
                id: pw2
                anchors.fill: parent
                anchors.leftMargin: 14 * kc.s
                anchors.rightMargin: 14 * kc.s
                verticalAlignment: TextInput.AlignVCenter
                clip: true
                echoMode: kc.showPw ? TextInput.Normal : TextInput.Password
                passwordCharacter: "•"
                color: Theme.cream
                selectionColor: Qt.alpha(Theme.vermLit, 0.4)
                font.family: Theme.font
                font.pixelSize: 12.5 * kc.s
                Keys.onReturnPressed: kc.send()
                Keys.onEnterPressed: kc.send()
                Keys.onEscapePressed: if (!Keyring.passive) Keyring.cancel()
                Text {
                    anchors.verticalCenter: parent.verticalCenter
                    visible: parent.text.length === 0
                    text: "Confirmer le mot de passe"
                    color: Theme.faint
                    font.family: Theme.font
                    font.pixelSize: 11.5 * kc.s
                }
            }
        }
        Text {
            visible: kc.mismatch
            text: "Les mots de passe ne correspondent pas"
            color: Theme.stateBad
            font.family: Theme.font
            font.pixelSize: 10 * kc.s
        }

        // ── Case à cocher proposée par le trousseau
        Item {
            visible: Keyring.choiceLabel.length > 0
            width: parent.width
            height: Math.max(22 * kc.s, choiceText.implicitHeight)
            Rectangle {
                id: box
                anchors.left: parent.left
                anchors.verticalCenter: parent.verticalCenter
                width: 16 * kc.s; height: width
                radius: 4 * kc.s
                color: kc.choice ? Ui.tileOn : "transparent"
                border.width: 1
                border.color: kc.choice ? Ui.tileOnEdge : Theme.frameBorder
                GlyphIcon {
                    anchors.centerIn: parent
                    visible: kc.choice
                    width: 10 * kc.s; height: width
                    name: "check"
                    color: Ui.tileOnText
                    stroke: 2.2
                }
            }
            Text {
                id: choiceText
                anchors.left: box.right
                anchors.leftMargin: 8 * kc.s
                anchors.right: parent.right
                anchors.verticalCenter: parent.verticalCenter
                wrapMode: Text.WordWrap
                text: Keyring.choiceLabel
                color: Theme.subtle
                font.family: Theme.font
                font.pixelSize: 10.5 * kc.s
            }
            MouseArea {
                anchors.fill: parent
                enabled: kc.shown
                cursorShape: Qt.PointingHandCursor
                onClicked: kc.choice = !kc.choice
            }
        }

        // ── Boutons (confirmation, ou validation d'un nouveau mot de passe)
        Row {
            visible: !kc.isPassword || kc.needConfirm
            width: parent.width
            spacing: 8 * kc.s
            Rectangle {
                id: cancelBtn
                width: Math.floor((parent.width - 8 * kc.s) / 2)
                height: 30 * kc.s
                radius: height / 2
                color: cancelArea.containsMouse ? Ui.tileOffHover : Ui.tileOff
                border.width: 1
                border.color: Ui.tileEdge
                Text {
                    anchors.centerIn: parent
                    text: Keyring.cancelLabel.length && Keyring.cancelLabel !== "Cancel" ? Keyring.cancelLabel : "Annuler"
                    color: Theme.cream
                    font.family: Theme.font
                    font.pixelSize: 11.5 * kc.s
                    font.weight: Font.DemiBold
                }
                MouseArea { id: cancelArea; anchors.fill: parent; hoverEnabled: true; enabled: kc.shown; cursorShape: Qt.PointingHandCursor; onClicked: Keyring.cancel() }
            }
            Rectangle {
                id: okBtn
                width: cancelBtn.width
                height: 30 * kc.s
                radius: height / 2
                opacity: kc.ready ? 1 : 0.45
                color: okArea.containsMouse && kc.ready ? Ui.tileOnHover : Ui.tileOn
                border.width: 1
                border.color: Ui.tileOnEdge
                Keys.onReturnPressed: kc.send()
                Keys.onEnterPressed: kc.send()
                Keys.onEscapePressed: if (!Keyring.passive) Keyring.cancel()
                Text {
                    anchors.centerIn: parent
                    text: Keyring.continueLabel.length && Keyring.continueLabel !== "Continue" ? Keyring.continueLabel : "Continuer"
                    color: Ui.tileOnText
                    font.family: Theme.font
                    font.pixelSize: 11.5 * kc.s
                    font.weight: Font.DemiBold
                }
                MouseArea { id: okArea; anchors.fill: parent; hoverEnabled: true; enabled: kc.shown && kc.ready; cursorShape: Qt.PointingHandCursor; onClicked: kc.send() }
            }
        }
    }
}
