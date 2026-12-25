import QtQuick
import QtQuick.Effects
import "../Singletons"

/**
 * Demande d'authentification polkit (AuthAgent) dans l'île, minimaliste :
 *   en-tête  : cadenas + titre lisible + × (annuler), ligne du délai (annulation à 60 s sans action) ;
 *   détail   : commande lancée en root, qui la demande ; commande destructrice = cadenas et bandeau rouges ;
 *   YubiKey  : point qui pulse comme la LED de la clé, « Touche ta
 *              YubiKey », bouton « Mot de passe » ;
 *   mot de passe : un seul champ arrondi, flèche d'envoi intégrée, erreur
 *              en rouge dessous.
 * pam_u2f passe en premier (/etc/pam.d/polkit-1) et ne peut pas être
 * interrompu : « Mot de passe » ouvre le champ tout de suite, et ce qui y
 * est validé part dès que PAM le demande (fin de l'attente de la clé).
 * Entrée valide, Échap annule.
 */
CardFrame {
    dialog: true
    id: ac

    readonly property var flow: AuthAgent.flow

    width: 300 * s
    height: col.implicitHeight + 24 * s


    /** pam_u2f attend un toucher de la clé (message « cue »). */
    readonly property bool touching: ac.flow !== null && !ac.flow.isResponseRequired
        && /touch|fido|authenticator|u2f/i.test(ac.flow.supplementaryMessage || "")
    /** « Mot de passe » cliqué pendant l'attente de la clé. */
    property bool wantPassword: false
    /** Mot de passe validé avant que PAM ne le demande : envoyé dès que possible. */
    property string queued: ""
    readonly property bool showKey: ac.touching && !ac.wantPassword

    function grab() {
        if (ac.shown && !ac.showKey) {
            pw.text = "";
            pw.forceActiveFocus();
        }
    }
    function reset() {
        ac.wantPassword = false;
        ac.queued = "";
        ac.u2fSeen = false;
        pw.text = "";
    }
    onShownChanged: { if (!shown) reset(); grab(); }
    /** Horloge du délai (ligne qui raccourcit). */
    property real now: Date.now()
    Timer { interval: 250; repeat: true; running: ac.shown; triggeredOnStart: true; onTriggered: ac.now = Date.now() }
    readonly property real reste: AuthAgent.deadline > 0 ? Math.max(0, Math.min(1, (AuthAgent.deadline - ac.now) / AuthAgent.timeoutMs)) : 1
    onFlowChanged: reset()
    onShowKeyChanged: grab()

    /** Vrai dès que pam_u2f a demandé de toucher la clé dans cette demande. */
    property bool u2fSeen: false
    /** Config « mot de passe d'abord » : champ vide + Entrée = passer à la YubiKey. */
    readonly property bool yubiChoice: AuthAgent.passwordFirst && !u2fSeen
        && ac.flow !== null && ac.flow.isResponseRequired && !ac.flow.responseVisible
    Connections {
        target: ac.flow
        ignoreUnknownSignals: true
        function onIsResponseRequiredChanged() {
            if (ac.flow.isResponseRequired && ac.queued.length > 0) {
                var q = ac.queued;
                ac.queued = "";
                AuthAgent.submit(q);
                return;
            }
            ac.grab();
        }
        function onSupplementaryMessageChanged() {
            if (/touch|fido|authenticator|u2f/i.test(ac.flow.supplementaryMessage || "")) {
                ac.u2fSeen = true;
                AuthAgent.keySeen = true;
            }
        }
    }
    /** Messages PAM en français : verrouillage pam_faillock, mauvais mot de passe. */
    function supText(m, isErr) {
        if (!m || /touch|fido|authenticator|u2f/i.test(m)) return "";
        var lock = m.match(/(\d+)\s*minutes?\s*left to unlock/i);
        if (lock) return "Compte verrouillé · réessaie dans " + lock[1] + " min";
        if (/locked/i.test(m)) return "Compte temporairement verrouillé";
        return isErr ? "Mot de passe incorrect" : m;
    }
    function send() {
        if (!ac.flow) return;
        if (!ac.flow.isResponseRequired) {
            // Encore dans l'attente de la clé : on garde le mot de passe pour après.
            if (pw.text.length > 0) { ac.queued = pw.text; pw.text = ""; }
            return;
        }
        // Champ vide : seulement pour passer à la YubiKey (sinon ce serait un
        // essai de mot de passe raté, compté par pam_faillock).
        if (pw.text.length === 0 && !ac.yubiChoice) return;
        AuthAgent.submit(pw.text);
        pw.text = "";
    }

    readonly property string sub: ac.supText(ac.flow ? ac.flow.supplementaryMessage : "",
                                             ac.flow && ac.flow.supplementaryIsError)
    readonly property bool isError: (ac.flow && ac.flow.supplementaryIsError) || ac.sub.indexOf("Compte") === 0

    component Ghost: Rectangle {
        id: g
        property string label: ""
        signal clicked()
        width: gText.implicitWidth + 20 * ac.s
        height: 26 * ac.s
        radius: height / 2
        color: gArea.containsMouse ? Qt.alpha(Theme.vermLit, 0.16) : "transparent"
        border.width: 1
        border.color: gArea.containsMouse ? Qt.alpha(Theme.vermLit, 0.45) : Theme.frameBorder
        Behavior on color { ColorAnimation { duration: Motion.fast } }
        Text {
            id: gText
            anchors.centerIn: parent
            text: g.label
            color: gArea.containsMouse ? Theme.cream : Theme.subtle
            font.family: Theme.font
            font.pixelSize: 10.5 * ac.s
            font.weight: Font.DemiBold
        }
        MouseArea {
            id: gArea
            anchors.fill: parent
            hoverEnabled: true
            enabled: ac.shown
            cursorShape: Qt.PointingHandCursor
            onClicked: g.clicked()
        }
    }

    Column {
        id: col
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.top: parent.top
        anchors.topMargin: 12 * ac.s
        anchors.leftMargin: 16 * ac.s
        anchors.rightMargin: 12 * ac.s
        spacing: 10 * ac.s

        // ── En-tête : cadenas, titre, ×
        Item {
            width: parent.width
            height: 20 * ac.s
            GlyphIcon {
                id: lockIcon
                anchors.verticalCenter: parent.verticalCenter
                width: 13 * ac.s
                height: 13 * ac.s
                name: "lock"
                color: AuthAgent.danger ? Theme.stateBad : Theme.vermLit
                stroke: 1.9
            }
            Text {
                anchors.left: lockIcon.right
                anchors.leftMargin: 8 * ac.s
                anchors.right: closeBtn.left
                anchors.rightMargin: 8 * ac.s
                anchors.verticalCenter: parent.verticalCenter
                elide: Text.ElideRight
                text: AuthAgent.title
                color: Theme.cream
                font.family: Theme.font
                font.pixelSize: 12.5 * ac.s
                font.weight: Font.DemiBold
            }
            Item {
                id: closeBtn
                anchors.right: parent.right
                anchors.verticalCenter: parent.verticalCenter
                width: 20 * ac.s
                height: 20 * ac.s
                GlyphIcon {
                    anchors.centerIn: parent
                    width: 10 * ac.s
                    height: 10 * ac.s
                    name: "close"
                    color: closeArea.containsMouse ? Theme.cream : Theme.iconDim
                    stroke: 2
                }
                MouseArea {
                    id: closeArea
                    anchors.fill: parent
                    anchors.margins: -4 * ac.s
                    hoverEnabled: true
                    enabled: ac.shown
                    cursorShape: Qt.PointingHandCursor
                    onClicked: AuthAgent.cancel()
                }
            }
        }

        // ── Délai : ligne qui raccourcit (rouge dans les 15 dernières secondes)
        Rectangle {
            width: parent.width * ac.reste
            height: 2 * ac.s
            radius: height / 2
            color: ac.reste < 0.25 ? Theme.stateBad : Qt.alpha(Theme.vermLit, 0.55)
            Behavior on width { NumberAnimation { duration: 240 } }
        }

        // ── Ce qui sera lancé en root, et qui le demande
        Column {
            visible: AuthAgent.cmd.length > 0 || AuthAgent.by.length > 0
            width: parent.width
            spacing: 3 * ac.s
            Text {
                visible: AuthAgent.cmd.length > 0
                width: parent.width
                elide: Text.ElideMiddle
                text: "› " + AuthAgent.cmd
                color: AuthAgent.danger ? Theme.stateBad : Theme.subtle
                font.family: "monospace"
                font.pixelSize: 10.5 * ac.s
            }
            Text {
                visible: AuthAgent.by.length > 0
                width: parent.width
                elide: Text.ElideRight
                text: "demandé par " + AuthAgent.by
                color: Theme.faint
                font.family: Theme.font
                font.pixelSize: 10 * ac.s
            }
        }
        // Commande destructrice : bandeau rouge
        Rectangle {
            visible: AuthAgent.danger
            width: parent.width
            height: dangerText.implicitHeight + 12 * ac.s
            radius: 10 * ac.s
            color: Qt.alpha(Theme.stateBad, 0.16)
            border.width: 1
            border.color: Qt.alpha(Theme.stateBad, 0.55)
            Text {
                id: dangerText
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.verticalCenter: parent.verticalCenter
                anchors.leftMargin: 10 * ac.s
                anchors.rightMargin: 10 * ac.s
                wrapMode: Text.Wrap
                text: "⚠ Commande destructrice : vérifie le disque visé avant de valider."
                color: Theme.stateBad
                font.family: Theme.font
                font.pixelSize: 10.5 * ac.s
                font.weight: Font.DemiBold
            }
        }

        // ── Attente de la YubiKey
        Item {
            visible: ac.showKey
            width: parent.width
            height: 26 * ac.s
            // Point qui pulse, comme la LED de la clé
            Item {
                id: led
                anchors.verticalCenter: parent.verticalCenter
                width: 13 * ac.s
                height: 13 * ac.s
                Rectangle {
                    anchors.centerIn: parent
                    width: parent.width
                    height: width
                    radius: width / 2
                    color: "transparent"
                    border.width: 1.5
                    border.color: Theme.vermLit
                    SequentialAnimation on scale {
                        running: ac.shown && ac.showKey
                        loops: Animation.Infinite
                        NumberAnimation { from: 0.45; to: 1.25; duration: Motion.ms(1100); easing.type: Easing.OutCubic }
                        PauseAnimation { duration: Motion.ms(250) }
                    }
                    SequentialAnimation on opacity {
                        running: ac.shown && ac.showKey
                        loops: Animation.Infinite
                        NumberAnimation { from: 0.9; to: 0; duration: Motion.ms(1100); easing.type: Easing.OutCubic }
                        PauseAnimation { duration: Motion.ms(250) }
                    }
                }
                Rectangle {
                    anchors.centerIn: parent
                    width: 5 * ac.s
                    height: width
                    radius: width / 2
                    color: Theme.vermLit
                }
            }
            Text {
                anchors.left: led.right
                anchors.leftMargin: 8 * ac.s
                anchors.verticalCenter: parent.verticalCenter
                text: "Touche ta YubiKey"
                color: Theme.subtle
                font.family: Theme.font
                font.pixelSize: 11 * ac.s
            }
            Ghost {
                anchors.right: parent.right
                anchors.verticalCenter: parent.verticalCenter
                label: "Mot de passe"
                onClicked: { ac.wantPassword = true; AuthAgent.touch(); }
            }
        }

        // ── Mot de passe : champ unique, flèche intégrée
        Rectangle {
            visible: !ac.showKey
            width: parent.width
            height: 32 * ac.s
            radius: height / 2
            color: Theme.frameBg
            border.width: 1
            border.color: ac.isError ? Qt.alpha(Theme.stateBad, 0.7)
                : pw.activeFocus ? Qt.alpha(Theme.vermLit, 0.6) : Theme.frameBorder
            Behavior on border.color { ColorAnimation { duration: Motion.fast } }
            TextInput {
                id: pw
                anchors.left: parent.left
                anchors.right: sendBtn.left
                anchors.top: parent.top
                anchors.bottom: parent.bottom
                anchors.leftMargin: 14 * ac.s
                anchors.rightMargin: 6 * ac.s
                verticalAlignment: TextInput.AlignVCenter
                clip: true
                enabled: ac.flow !== null && ac.queued.length === 0
                echoMode: ac.flow && ac.flow.responseVisible ? TextInput.Normal : TextInput.Password
                passwordCharacter: "•"
                color: Theme.cream
                selectionColor: Qt.alpha(Theme.vermLit, 0.4)
                font.family: Theme.font
                font.pixelSize: 12.5 * ac.s
                onTextChanged: AuthAgent.touch()
                Keys.onReturnPressed: ac.send()
                Keys.onEnterPressed: ac.send()
                Keys.onEscapePressed: AuthAgent.cancel()
                Text {
                    anchors.verticalCenter: parent.verticalCenter
                    visible: parent.text.length === 0
                    text: ac.queued.length > 0 ? "Envoi après la YubiKey…"
                        : ac.flow && !ac.flow.isResponseRequired && !ac.touching ? "Vérification…"
                        : ac.yubiChoice ? "Mot de passe, ou Entrée pour la YubiKey"
                        : "Mot de passe"
                    color: Theme.faint
                    font.family: Theme.font
                    font.pixelSize: 11.5 * ac.s
                }
            }
            Rectangle {
                id: sendBtn
                anchors.right: parent.right
                anchors.rightMargin: 4 * ac.s
                anchors.verticalCenter: parent.verticalCenter
                width: 24 * ac.s
                height: 24 * ac.s
                radius: width / 2
                readonly property bool ready: pw.text.length > 0
                color: ready ? Qt.alpha(Theme.vermLit, sendArea.containsMouse ? 0.34 : 0.2) : "transparent"
                Behavior on color { ColorAnimation { duration: Motion.fast } }
                GlyphIcon {
                    anchors.centerIn: parent
                    width: 11 * ac.s
                    height: 11 * ac.s
                    name: "arrow-up"
                    rotation: 90
                    color: sendBtn.ready ? Theme.cream : Theme.faint
                    stroke: 2
                }
                MouseArea {
                    id: sendArea
                    anchors.fill: parent
                    hoverEnabled: true
                    enabled: ac.shown
                    cursorShape: Qt.PointingHandCursor
                    onClicked: ac.send()
                }
            }
        }

        // ── Erreur / message PAM (rien quand tout va bien)
        Text {
            visible: text.length > 0 && !ac.showKey
            width: parent.width
            leftPadding: 4 * ac.s
            wrapMode: Text.Wrap
            text: ac.sub
            color: ac.isError ? Theme.stateBad : Theme.subtle
            font.family: Theme.font
            font.pixelSize: 10 * ac.s
        }
    }
}
