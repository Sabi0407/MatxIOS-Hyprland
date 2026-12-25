import QtQuick
import "../Singletons"

/**
 * Bas de la carte de survol, pour tous les affichages de l'île : « Micro actif · appli » et « Webcam active · appli ».
 * Clic sur la ligne du micro : le couper / le remettre.
 */
Column {
    id: lines

    property real s: 1
    property bool live: false
    /** Largeur disponible : le nom de l'application est coupé au-delà. */
    property real maxW: 240 * s

    function appsText(list) { return list.map(function (a) { return a.charAt(0).toUpperCase() + a.slice(1); }).join(", "); }

    Repeater {
        model: [
            { on: MicUse.active, mic: true, icon: MicUse.muted ? "mic-off" : "mic", color: MicUse.muted ? Theme.stateMid : Theme.stateGood,
              text: (MicUse.muted ? "Micro coupé · " : "Micro actif · ") + lines.appsText(MicUse.apps) },
            { on: Camera.inUse, mic: false, icon: "webcam", color: Theme.stateGood,
              text: "Webcam active" + (Camera.users.length ? " · " + lines.appsText(Camera.users.split(", ")) : "") }
        ]
        delegate: Item {
            id: use
            required property var modelData
            visible: modelData.on
            anchors.horizontalCenter: parent ? parent.horizontalCenter : undefined
            width: useRow.width
            height: 18 * lines.s

            Row {
                id: useRow
                anchors.verticalCenter: parent.verticalCenter
                spacing: 6 * lines.s
                GlyphIcon {
                    anchors.verticalCenter: parent.verticalCenter
                    width: 11 * lines.s
                    height: width
                    name: use.modelData.icon
                    color: use.modelData.color
                    stroke: 2.2
                }
                Text {
                    anchors.verticalCenter: parent.verticalCenter
                    width: Math.min(implicitWidth, lines.maxW)
                    elide: Text.ElideRight
                    textFormat: Text.PlainText
                    text: use.modelData.text
                    color: Theme.cream
                    font.family: Theme.font
                    font.pixelSize: 10.5 * lines.s
                    font.weight: Font.DemiBold
                }
            }
            MouseArea {
                anchors.fill: parent
                enabled: lines.live && use.modelData.mic
                cursorShape: enabled ? Qt.PointingHandCursor : Qt.ArrowCursor
                onClicked: MicUse.toggleMute()
            }
        }
    }
}
