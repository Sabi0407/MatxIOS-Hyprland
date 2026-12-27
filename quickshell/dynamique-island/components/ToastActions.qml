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

        NotifChip {
            required property var modelData
            required property int index
            s: root.s
            label: modelData.text
            main: index === 0
            onClicked: {
                modelData.invoke();
                if (modelData.identifier === "default")
                    Notifs.raiseWindow(root.notif);
                root.done();
            }
        }
    }
}
