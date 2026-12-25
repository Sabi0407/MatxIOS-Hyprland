pragma ComponentBehavior: Bound

import QtQuick
import "../Singletons"

/**
 * Boutons d'action d'une notification (« Ouvrir », « Marquer comme lu »…), communs aux deux toasts (Toast et ToastStrip).
 * La première action est mise en avant ; l'action « default » met aussi la fenêtre de l'appli au premier plan.
 */
Flow {
    id: root

    property real s: 1
    required property var notif
    /** Actions de la notification (déjà filtrées : texte non vide). */
    property var acts: []
    signal done()

    visible: acts.length > 0
    /** Les boutons passent à la ligne quand la carte est étroite (petit écran, longs libellés) au lieu de déborder. */
    width: parent ? parent.width : implicitWidth
    spacing: 6 * s
    topPadding: 4 * s

    Repeater {
        model: root.acts

        Rectangle {
            id: actPill
            required property var modelData
            required property int index

            height: Ui.chipH * root.s
            width: actText.implicitWidth + 20 * root.s
            radius: 999
            color: Ui.material ? (actPillArea.containsMouse ? Qt.alpha(Theme.vermLit, 0.30) : Qt.alpha(Theme.vermLit, actPill.index === 0 ? 0.20 : 0.10))
                : Ui.slab(1)
            border.width: Ui.material ? 0 : 1
            border.color: Ui.flat ? ("transparent") : (Theme.border)
            Behavior on color { ColorAnimation { duration: Motion.fast } }

            Text {
                id: actText
                anchors.centerIn: parent
                text: actPill.modelData.text
                color: actPill.index === 0 ? Theme.vermLit : Theme.dim
                font.family: Theme.font
                font.pixelSize: 10 * root.s
                font.weight: Font.DemiBold
            }

            transform: PressScale { item: actPill; pressed: actPillArea.pressed }
            MouseArea {
                id: actPillArea
                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: {
                    actPill.modelData.invoke();
                    if (actPill.modelData.identifier === "default")
                        Notifs.raiseWindow(root.notif);
                    root.done();
                }
            }
        }
    }
}
