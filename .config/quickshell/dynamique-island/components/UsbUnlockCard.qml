import QtQuick
import QtQuick.Effects
import "../Singletons"

/**
 * Déverrouillage d'une clé USB chiffrée (UsbKey), même famille que AuthCard :
 *   en-tête  : picto USB + « Clé USB chiffrée » + × (ne plus proposer) ;
 *   détail   : étiquette du conteneur et taille ;
 *   champ    : phrase de passe déjà active, œil (afficher / masquer), flèche ;
 *   mémoire  : Une fois · Cette session · Toujours (voir UsbKey) ;
 *   erreur   : « Phrase de passe incorrecte » en rouge.
 * S'ouvre seule quand une clé verrouillée est branchée. Entrée valide,
 * Échap ferme.
 */
CardFrame {
    dialog: true
    id: uc

    property bool showPw: false
    /** Mémorisation choisie : "once" | "session" | "always". */
    property string mode: "once"

    width: 300 * s
    height: col.implicitHeight + 24 * s


    function grab() {
        if (uc.shown) {
            pw.text = "";
            uc.showPw = false;
            pw.forceActiveFocus();
        }
    }
    onShownChanged: grab()
    Connections {
        target: UsbKey
        // Le choix « Une fois / Cette session / Toujours » ne repart de « Une fois » qu'à la fermeture réelle de la demande
        // (et pas quand la carte change d'écran ou perd le focus un instant : le choix paraissait collé sur « Une fois »).
        function onRequestedChanged() { if (!UsbKey.requested) uc.mode = "once"; }
        function onErrorChanged() { if (UsbKey.error.length) { pw.text = ""; pw.forceActiveFocus(); } }
    }
    function send() {
        if (pw.text.length && !UsbKey.busy)
            UsbKey.unlock(pw.text, uc.mode);
    }

    Column {
        id: col
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.top: parent.top
        anchors.topMargin: 12 * uc.s
        anchors.leftMargin: 16 * uc.s
        anchors.rightMargin: 12 * uc.s
        spacing: 10 * uc.s

        // ── En-tête : USB, titre, ×
        Item {
            width: parent.width
            height: 20 * uc.s
            GlyphIcon {
                id: usbIcon
                anchors.verticalCenter: parent.verticalCenter
                width: 13 * uc.s
                height: 13 * uc.s
                name: "usb"
                color: Theme.vermLit
                stroke: 1.9
            }
            Column {
                anchors.left: usbIcon.right
                anchors.leftMargin: 8 * uc.s
                anchors.right: closeBtn.left
                anchors.rightMargin: 8 * uc.s
                anchors.verticalCenter: parent.verticalCenter
                Text {
                    width: parent.width
                    elide: Text.ElideRight
                    text: "Clé USB chiffrée"
                    color: Theme.cream
                    font.family: Theme.font
                    font.pixelSize: 12.5 * uc.s
                    font.weight: Font.DemiBold
                }
            }
            Item {
                id: closeBtn
                anchors.right: parent.right
                anchors.verticalCenter: parent.verticalCenter
                width: 20 * uc.s
                height: 20 * uc.s
                GlyphIcon {
                    anchors.centerIn: parent
                    width: 10 * uc.s
                    height: 10 * uc.s
                    name: "close"
                    color: closeArea.containsMouse ? Theme.cream : Theme.iconDim
                    stroke: 2
                }
                MouseArea {
                    id: closeArea
                    anchors.fill: parent
                    anchors.margins: -4 * uc.s
                    hoverEnabled: true
                    enabled: uc.shown
                    cursorShape: Qt.PointingHandCursor
                    onClicked: UsbKey.dismiss()
                }
            }
        }

        Text {
            width: parent.width
            leftPadding: 2 * uc.s
            elide: Text.ElideRight
            text: (UsbKey.label || UsbKey.device) + (UsbKey.size ? " · " + UsbKey.size : "")
            color: Theme.subtle
            font.family: Theme.font
            font.pixelSize: 10.5 * uc.s
        }

        // ── Phrase de passe : champ unique, œil, flèche
        Rectangle {
            width: parent.width
            height: 32 * uc.s
            radius: height / 2
            color: Theme.frameBg
            border.width: 1
            border.color: UsbKey.error.length ? Qt.alpha(Theme.stateBad, 0.7)
                : pw.activeFocus ? Qt.alpha(Theme.vermLit, 0.6) : Theme.frameBorder
            Behavior on border.color { ColorAnimation { duration: Motion.fast } }

            TextInput {
                id: pw
                anchors.left: parent.left
                anchors.right: tools.left
                anchors.top: parent.top
                anchors.bottom: parent.bottom
                anchors.leftMargin: 14 * uc.s
                anchors.rightMargin: 6 * uc.s
                verticalAlignment: TextInput.AlignVCenter
                clip: true
                enabled: !UsbKey.busy
                echoMode: uc.showPw ? TextInput.Normal : TextInput.Password
                passwordCharacter: "•"
                color: Theme.cream
                selectionColor: Qt.alpha(Theme.vermLit, 0.4)
                font.family: Theme.font
                font.pixelSize: 12.5 * uc.s
                Keys.onReturnPressed: uc.send()
                Keys.onEnterPressed: uc.send()
                Keys.onEscapePressed: UsbKey.dismiss()
                // Tab : choix suivant (Une fois → Cette session → Toujours)
                Keys.onTabPressed: uc.mode = uc.mode === "once" ? "session" : uc.mode === "session" ? "always" : "once"
                Text {
                    anchors.verticalCenter: parent.verticalCenter
                    visible: parent.text.length === 0
                    text: UsbKey.busy ? "Déverrouillage…" : "Phrase de passe"
                    color: Theme.faint
                    font.family: Theme.font
                    font.pixelSize: 11.5 * uc.s
                }
            }

            Row {
                id: tools
                anchors.right: parent.right
                anchors.rightMargin: 4 * uc.s
                anchors.verticalCenter: parent.verticalCenter
                spacing: 4 * uc.s

                Item {
                    anchors.verticalCenter: parent.verticalCenter
                    width: 22 * uc.s
                    height: 22 * uc.s
                    GlyphIcon {
                        anchors.centerIn: parent
                        width: 12 * uc.s
                        height: 12 * uc.s
                        name: uc.showPw ? "eye-off" : "eye"
                        color: eyeArea.containsMouse ? Theme.cream : Theme.iconDim
                        stroke: 1.8
                    }
                    MouseArea {
                        id: eyeArea
                        anchors.fill: parent
                        hoverEnabled: true
                        enabled: uc.shown
                        cursorShape: Qt.PointingHandCursor
                        onClicked: { uc.showPw = !uc.showPw; pw.forceActiveFocus(); }
                    }
                }

                Rectangle {
                    id: sendBtn
                    anchors.verticalCenter: parent.verticalCenter
                    width: 24 * uc.s
                    height: 24 * uc.s
                    radius: width / 2
                    readonly property bool ready: pw.text.length > 0 && !UsbKey.busy
                    color: ready ? Qt.alpha(Theme.vermLit, sendArea.containsMouse ? 0.34 : 0.2) : "transparent"
                    Behavior on color { ColorAnimation { duration: Motion.fast } }
                    GlyphIcon {
                        anchors.centerIn: parent
                        width: 11 * uc.s
                        height: 11 * uc.s
                        name: "arrow-up"
                        rotation: 90
                        color: sendBtn.ready ? Theme.cream : Theme.faint
                        stroke: 2
                    }
                    MouseArea {
                        id: sendArea
                        anchors.fill: parent
                        hoverEnabled: true
                        enabled: uc.shown
                        cursorShape: Qt.PointingHandCursor
                        onClicked: uc.send()
                    }
                }
            }
        }

        // ── Mémoriser : trois choix, un seul actif
        Rectangle {
            id: seg
            width: parent.width
            height: 26 * uc.s
            radius: height / 2
            color: "transparent"
            border.width: 1
            border.color: Theme.frameBorder
            readonly property var opts: [
                { k: "once", t: "Une fois" },
                { k: "session", t: "Cette session" },
                { k: "always", t: "Toujours" }
            ]
            Rectangle {
                // Pastille du choix actif (glisse d'une option à l'autre)
                readonly property int idx: uc.mode === "session" ? 1 : uc.mode === "always" ? 2 : 0
                x: 2 + idx * (seg.width - 4) / 3
                y: 2
                width: (seg.width - 4) / 3
                height: seg.height - 4
                radius: height / 2
                color: Qt.alpha(Theme.vermLit, 0.22)
                border.width: 1
                border.color: Qt.alpha(Theme.vermLit, 0.55)
                Behavior on x { NumberAnimation { duration: Motion.fast; easing.type: Motion.easeStandard } }
            }
            Row {
                anchors.fill: parent
                anchors.margins: 2
                Repeater {
                    model: seg.opts
                    Item {
                        id: opt
                        required property var modelData
                        width: (seg.width - 4) / 3
                        height: seg.height - 4
                        Text {
                            anchors.centerIn: parent
                            text: opt.modelData.t
                            color: uc.mode === opt.modelData.k ? Theme.cream : (optArea.containsMouse ? Theme.subtle : Theme.faint)
                            font.family: Theme.font
                            font.pixelSize: 10 * uc.s
                            font.weight: uc.mode === opt.modelData.k ? Font.DemiBold : Font.Normal
                        }
                        MouseArea {
                            id: optArea
                            anchors.fill: parent
                            hoverEnabled: true
                            enabled: uc.shown && !UsbKey.busy
                            cursorShape: Qt.PointingHandCursor
                            onClicked: { uc.mode = opt.modelData.k; pw.forceActiveFocus(); }
                        }
                    }
                }
            }
        }
        Text {
            width: parent.width
            leftPadding: 4 * uc.s
            wrapMode: Text.Wrap
            text: uc.mode === "always" ? "Déverrouillée toute seule à chaque branchement (trousseau de connexion)"
                : uc.mode === "session" ? "Déverrouillée toute seule jusqu'à la fermeture de session"
                : "Phrase demandée à chaque branchement"
            color: Theme.faint
            font.family: Theme.font
            font.pixelSize: 9.5 * uc.s
        }

        Text {
            visible: text.length > 0
            width: parent.width
            leftPadding: 4 * uc.s
            wrapMode: Text.Wrap
            text: UsbKey.error
            color: Theme.stateBad
            font.family: Theme.font
            font.pixelSize: 10 * uc.s
        }
    }
}
