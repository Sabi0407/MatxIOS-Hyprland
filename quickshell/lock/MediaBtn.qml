import QtQuick
import "Singletons"

// Bouton média (précédent / suivant / lecture / pause) avec les icônes Material de l'île.
// `tonal` : rond plein (bouton principal Material 3).
Item {
    id: b
    property string kind: "play"      // prev | next | play | pause
    property color color: "white"
    property color bgColor: "transparent"
    property bool tonal: false
    property bool enabledBtn: true
    signal clicked()
    width: 34; height: 34
    opacity: enabledBtn ? (ma.pressed ? 0.7 : 1.0) : 0.3
    scale: ma.pressed ? 0.92 : (ma.containsMouse ? 1.06 : 1.0)
    Behavior on scale { NumberAnimation { duration: LockMotion.ms(100) } }
    Behavior on opacity { NumberAnimation { duration: LockMotion.ms(120) } }
    Rectangle { anchors.fill: parent; radius: width / 2; color: b.bgColor; visible: b.tonal }
    MatIcon { anchors.centerIn: parent; width: parent.width * (b.tonal ? 0.62 : 0.78); height: width; name: b.kind; color: b.color }
    MouseArea { id: ma; anchors.fill: parent; hoverEnabled: true; enabled: b.enabledBtn; onClicked: b.clicked() }
}
