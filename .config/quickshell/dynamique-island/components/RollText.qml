// Texte dont chaque caractère défile quand il change (heure de l'île) : l'ancien monte et s'efface, le nouveau arrive d'en bas.
import QtQuick
import "../Singletons"

Item {
    id: root

    property string text: ""
    property color color: Theme.cream
    property font font

    implicitWidth: row.implicitWidth
    implicitHeight: probe.implicitHeight

    Text { id: probe; visible: false; text: "0"; font: root.font }

    Row {
        id: row
        Repeater {
            model: root.text.length
            delegate: Item {
                id: cell
                required property int index
                readonly property string ch: root.text.charAt(index)
                property string shown: ""
                // Chiffres à largeur fixe (celle du « 0 ») : avec une police proportionnelle (Roboto Flex en Material),
                // l'heure ne bouge plus d'une minute à l'autre (22/12/2026).
                readonly property bool digit: ch >= "0" && ch <= "9"
                width: digit ? Math.max(probe.implicitWidth, cur.implicitWidth) : cur.implicitWidth
                height: probe.implicitHeight
                clip: true
                Component.onCompleted: shown = ch
                onChChanged: {
                    if (shown === "" || ch === shown) { shown = ch; return; }
                    old.text = shown;
                    shown = ch;
                    roll.restart();
                }
                Text { id: cur; x: Math.round((cell.width - implicitWidth) / 2); text: cell.shown; font: root.font; color: root.color }
                Text { id: old; x: Math.round((cell.width - implicitWidth) / 2); opacity: 0; font: root.font; color: root.color }
                ParallelAnimation {
                    id: roll
                    NumberAnimation { target: cur; property: "y"; from: cell.height * 0.6; to: 0; duration: Motion.ms(460); easing.type: Easing.OutCubic }
                    NumberAnimation { target: cur; property: "opacity"; from: 0; to: 1; duration: Motion.ms(360) }
                    NumberAnimation { target: old; property: "y"; from: 0; to: -cell.height * 0.6; duration: Motion.ms(340); easing.type: Easing.InCubic }
                    NumberAnimation { target: old; property: "opacity"; from: 1; to: 0; duration: Motion.ms(260) }
                }
            }
        }
    }
}
