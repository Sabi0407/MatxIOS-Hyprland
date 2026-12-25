import QtQuick
import QtQuick.Controls
import "../Singletons"

/**
 * Infobulle « i » de la fenêtre Réglages : une vraie fenêtre flottante (Popup) au-dessus
 * de tout, donc jamais coupée par la page ni cachée sous la ligne suivante. Texte sur
 * plusieurs lignes (largeur plafonnée), fond opaque pour rester lisible en Glass comme
 * en Material. S'ouvre après un court délai de survol ; `show` vient du HoverHandler de l'hôte.
 */
Item {
    id: root

    property string title: ""
    property string desc: ""
    property bool show: false

    // Largeur : confortable pour la lecture, jamais plus large que la fenêtre.
    readonly property real maxW: Math.min(320, (root.Window.window ? root.Window.window.width : 400) - 32)

    Timer {
        id: delay
        interval: 300
        onTriggered: pop.open()
    }
    onShowChanged: {
        if (show) delay.restart();
        else { delay.stop(); pop.close(); }
    }

    Popup {
        id: pop
        parent: root
        // Sous l'icône ; remonte au-dessus si le bas de la fenêtre est trop proche.
        x: 0
        y: {
            var win = root.Window.window;
            if (!win) return root.height + 8;
            var below = root.mapToItem(null, 0, root.height + 8).y;
            return below + height > win.height - 8 ? -height - 8 : root.height + 8;
        }
        padding: 0
        modal: false
        focus: false
        closePolicy: Popup.NoAutoClose
        enter: Transition {
            NumberAnimation { property: "opacity"; from: 0; to: 1; duration: Motion.fast }
        }
        exit: Transition {
            NumberAnimation { property: "opacity"; from: 1; to: 0; duration: Motion.ms(80) }
        }
        background: Rectangle {
            radius: Ui.material ? 16 : 10
            // Opaque dans les deux styles : l'infobulle doit rester lisible sur n'importe quelle carte.
            color: Qt.alpha(Ui.material ? Ui.popup : Qt.tint(Theme.cardTop, Qt.alpha(Theme.cream, 0.06)), 1)
            border.width: Ui.material ? 0 : 1
            border.color: Theme.frameBorder
        }
        contentItem: Column {
            width: root.maxW
            spacing: 4
            topPadding: 11
            bottomPadding: 12
            leftPadding: 14
            rightPadding: 14
            Text {
                visible: text.length > 0
                width: root.maxW - 28
                text: root.title
                wrapMode: Text.WordWrap
                color: Theme.cream
                font.family: Theme.fontUi
                font.pixelSize: 12
                font.weight: Font.DemiBold
            }
            Text {
                visible: text.length > 0
                width: root.maxW - 28
                text: root.desc
                wrapMode: Text.WordWrap
                lineHeight: 1.15
                color: Qt.alpha(Theme.cream, 0.78)
                font.family: Theme.fontUi
                font.pixelSize: 12
            }
        }
    }
}
