// Bulle « état » (Bubble) : bleu foncé, seulement quand le mode nuit ou « Ne pas déranger » est actif. Un clic coupe.
import QtQuick
import "../Singletons"

Capsule {
    id: sb

    bigger: true
    waveAmp: 0
    width: baseH + (icons.count > 1 ? 22 * s : 0)

    Rectangle { anchors.fill: parent; radius: sb.radius; color: Ui.deepOn }

    Row {
        anchors.centerIn: parent
        spacing: 8 * sb.s
        Repeater {
            id: icons
            model: (NightLight.warmNow ? ["moon"] : []).concat(Flags.dnd ? ["dnd"] : [])
            delegate: GlyphIcon {
                required property string modelData
                width: 14 * sb.s
                height: width
                forceMaterial: true
                name: modelData
                color: Theme.cream
                stroke: 2
                MouseArea {
                    anchors.fill: parent
                    anchors.margins: -5 * sb.s
                    enabled: sb.shown
                    cursorShape: Qt.PointingHandCursor
                    onClicked: {
                        if (parent.modelData === "moon") NightLight.toggleNow();
                        else Flags.dnd = false;
                    }
                }
            }
        }
    }
}
