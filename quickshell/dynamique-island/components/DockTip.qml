// Info-bulle courte du dock : un titre, puis une petite souris (bouton gauche ou droit allumé) par action.
// Le texte reçu garde l'ancienne forme « Titre · clic : action · clic droit : action · raccourci ».
import QtQuick
import "../Singletons"

Rectangle {
    id: tip

    property string text: ""
    readonly property var parts: text.split(" · ")
    readonly property var hints: parts.slice(1).map(function (p) {
        var m = /^(clic droit|clic)\s*:\s*(.*)$/.exec(p);
        if (!m) return { side: "", label: p };
        return { side: m[1] === "clic" ? "left" : "right", label: m[2].replace(/\s*\([^)]*\)/g, "") };
    })

    width: row.implicitWidth + 18
    height: 24
    radius: 12
    color: Theme.cardTop
    border.width: 1
    border.color: Ui.edge

    Row {
        id: row
        anchors.centerIn: parent
        spacing: 9
        Text {
            anchors.verticalCenter: parent.verticalCenter
            text: tip.parts[0]
            color: Theme.cream
            font.family: Theme.font
            font.pixelSize: 11
            font.weight: Font.DemiBold
        }
        Repeater {
            model: tip.hints
            delegate: Row {
                id: hint
                required property var modelData
                anchors.verticalCenter: parent.verticalCenter
                spacing: 4
                Item {
                    visible: hint.modelData.side !== ""
                    anchors.verticalCenter: parent.verticalCenter
                    width: 9
                    height: 13
                    Rectangle { anchors.fill: parent; radius: 4.5; color: "transparent"; border.width: 1; border.color: Qt.alpha(Theme.cream, 0.6) }
                    Rectangle { x: hint.modelData.side === "left" ? 1 : 4.5; y: 1; width: 3.5; height: 5; radius: 1.5; color: Theme.vermLit }
                }
                Text {
                    anchors.verticalCenter: parent.verticalCenter
                    text: hint.modelData.label
                    color: Theme.dim
                    font.family: Theme.font
                    font.pixelSize: 11
                }
            }
        }
    }
}
