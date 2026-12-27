import QtQuick
import "../Singletons"

/**
 * Demande d'authentification polkit (AuthAgent) dans l'île : ce qui va être lancé en root et par qui (case rouge si la commande est
 * destructrice), le temps restant (annulation après 60 s sans action), puis la YubiKey ou le mot de passe.
 * pam_u2f passe en premier (/etc/pam.d/polkit-1) et ne peut pas être interrompu : « Mot de passe » ouvre le champ tout de suite, et
 * ce qui y est validé part dès que PAM le demande (fin de l'attente de la clé). Entrée valide, Échap annule.
 */
CardFrame {
    id: ac

    dialog: true
    readonly property var flow: AuthAgent.flow

    width: 300 * s
    height: col.implicitHeight + 28 * s

    /** pam_u2f attend un toucher de la clé (message « cue »). */
    readonly property bool touching: ac.flow !== null && !ac.flow.isResponseRequired
        && /touch|fido|authenticator|u2f/i.test(ac.flow.supplementaryMessage || "")
    /** « Mot de passe » cliqué pendant l'attente de la clé. */
    property bool wantPassword: false
    /** Mot de passe validé avant que PAM ne le demande : envoyé dès que possible. */
    property string queued: ""
    readonly property bool showKey: ac.touching && !ac.wantPassword

    function grab() {
        if (ac.shown && !ac.showKey) pw.grab();
        else if (ac.shown) ac.forceActiveFocus();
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

    Keys.onEscapePressed: AuthAgent.cancel()

    Column {
        id: col
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.top: parent.top
        anchors.topMargin: 15 * ac.s
        anchors.leftMargin: 5 * ac.s
        anchors.rightMargin: 5 * ac.s
        spacing: 8 * ac.s

        PageHead {
            s: ac.s
            title: "AUTORISATION"
            action: "Annuler"
            onActed: AuthAgent.cancel()
        }

        // ── Ce qui sera lancé en root, et qui le demande
        Case {
            width: parent.width
            height: what.implicitHeight + 24 * ac.s
            s: ac.s
            color: AuthAgent.danger ? Qt.alpha(Theme.stateBad, 0.18) : Ui.tileOff
            border.color: AuthAgent.danger ? Qt.alpha(Theme.stateBad, 0.55) : Ui.tileEdge

            component Line: Text {
                visible: text.length > 0
                width: parent.width
                color: Theme.subtle
                font.family: Theme.font
                font.pixelSize: 10.5 * ac.s
                font.weight: Font.Medium
            }
            Column {
                id: what
                anchors.left: parent.left
                anchors.leftMargin: 14 * ac.s
                anchors.right: parent.right
                anchors.rightMargin: 14 * ac.s
                y: 11 * ac.s
                spacing: 3 * ac.s
                Line {
                    text: AuthAgent.title
                    wrapMode: Text.Wrap
                    maximumLineCount: 2
                    elide: Text.ElideRight
                    color: Theme.cream
                    font.pixelSize: 13 * ac.s
                    font.weight: Font.DemiBold
                }
                Line {
                    text: AuthAgent.cmd
                    elide: Text.ElideMiddle
                    color: AuthAgent.danger ? Theme.stateBad : Theme.cream
                    font.family: "monospace"
                }
                Line { text: AuthAgent.by.length ? "Demandé par " + AuthAgent.by : ""; elide: Text.ElideRight }
                Line {
                    visible: AuthAgent.danger
                    text: "Commande destructrice : vérifie le disque visé avant de valider."
                    wrapMode: Text.Wrap
                    color: Theme.stateBad
                    font.weight: Font.DemiBold
                }
            }
            // Temps restant : la ligne raccourcit, en rouge dans les 15 dernières secondes.
            Rectangle {
                anchors.left: parent.left
                anchors.leftMargin: 14 * ac.s
                anchors.bottom: parent.bottom
                anchors.bottomMargin: 6 * ac.s
                width: (parent.width - 28 * ac.s) * ac.reste
                height: 2 * ac.s
                radius: height / 2
                color: ac.reste < 0.25 ? Theme.stateBad : Theme.vermLit
                Behavior on width { NumberAnimation { duration: 240 } }
            }
        }

        // ── Attente de la YubiKey : un point qui pulse comme la LED de la clé
        Case {
            visible: ac.showKey
            width: parent.width
            height: 46 * ac.s
            s: ac.s
            lit: true
            Item {
                id: led
                anchors.left: parent.left
                anchors.leftMargin: 14 * ac.s
                anchors.verticalCenter: parent.verticalCenter
                width: 14 * ac.s
                height: 14 * ac.s
                Rectangle {
                    anchors.fill: parent
                    radius: width / 2
                    color: "transparent"
                    border.width: 1.5
                    border.color: Theme.cream
                    NumberAnimation on opacity {
                        running: ac.shown && ac.showKey
                        loops: Animation.Infinite
                        from: 0.9; to: 0; duration: Motion.ms(1300); easing.type: Easing.OutCubic
                    }
                    NumberAnimation on scale {
                        running: ac.shown && ac.showKey
                        loops: Animation.Infinite
                        from: 0.45; to: 1.3; duration: Motion.ms(1300); easing.type: Easing.OutCubic
                    }
                }
                Rectangle {
                    anchors.centerIn: parent
                    width: 6 * ac.s
                    height: width
                    radius: width / 2
                    color: Theme.cream
                }
            }
            Text {
                anchors.left: led.right
                anchors.leftMargin: 11 * ac.s
                anchors.verticalCenter: parent.verticalCenter
                text: "Touche ta YubiKey"
                color: Theme.cream
                font.family: Theme.font
                font.pixelSize: 11.5 * ac.s
                font.weight: Font.DemiBold
            }
            CaseBouton {
                anchors.right: parent.right
                anchors.rightMargin: 8 * ac.s
                anchors.verticalCenter: parent.verticalCenter
                s: ac.s
                width: 98 * ac.s
                height: 30 * ac.s
                label: "Mot de passe"
                onClicked: { ac.wantPassword = true; AuthAgent.touch(); }
            }
        }

        CaseSecret {
            id: pw
            visible: !ac.showKey
            width: parent.width
            s: ac.s
            secret: !revealed && !(ac.flow && ac.flow.responseVisible)
            bad: ac.isError && text.length === 0
            input.enabled: ac.flow !== null && ac.queued.length === 0
            placeholder: ac.queued.length > 0 ? "Envoi après la YubiKey…"
                : ac.flow && !ac.flow.isResponseRequired && !ac.touching ? "Vérification…"
                : ac.yubiChoice ? "Mot de passe, ou Entrée pour la YubiKey"
                : "Mot de passe"
            onTextChanged: AuthAgent.touch()
            onAccepted: ac.send()
        }

        // ── Erreur ou message de PAM (rien quand tout va bien)
        Text {
            visible: text.length > 0 && !ac.showKey
            width: parent.width
            horizontalAlignment: Text.AlignHCenter
            wrapMode: Text.Wrap
            text: ac.sub
            color: ac.isError ? Theme.stateBad : Theme.subtle
            font.family: Theme.font
            font.pixelSize: 10.5 * ac.s
            font.weight: Font.Medium
        }
    }
}
