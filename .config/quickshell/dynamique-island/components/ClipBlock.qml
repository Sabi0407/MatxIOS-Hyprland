import QtQuick
import "../Singletons"

/**
 * Bloc « Presse-papiers » du centre de contrôle : les trois derniers éléments copiés (cliphist). Un clic remet l'élément
 * dans le presse-papiers. Les images s'affichent par leur taille.
 */
CcCard {
    id: blk

    title: "Presse-papiers"
    glyph: "clipboard"
    summary: Cliphist.count + (Cliphist.count > 1 ? " éléments" : " élément")
    /** Dernier élément remis dans le presse-papiers (confirmation « copié » de 1,2 s). */
    property string copiedId: ""
    Timer { id: copiedTimer; interval: 1200; onTriggered: blk.copiedId = "" }

    Column {
        anchors.fill: parent
        spacing: 1 * blk.s
        Repeater {
            model: Cliphist.entries.slice(0, 3)
            delegate: Rectangle {
                id: row
                required property var modelData
                width: parent.width
                height: 16 * blk.s
                radius: 8 * blk.s
                color: rowMa.containsMouse ? Qt.alpha(Theme.cream, 0.10) : "transparent"
                Behavior on color { ColorAnimation { duration: Motion.fast } }
                Text {
                    anchors.left: parent.left
                    anchors.leftMargin: 8 * blk.s
                    anchors.right: tag.left
                    anchors.rightMargin: 8 * blk.s
                    anchors.verticalCenter: parent.verticalCenter
                    text: Notifs.hideContent ? "Contenu masqué"
                        : (row.modelData.isImage ? "Image" : String(row.modelData.preview || "").replace(/\s+/g, " ").trim())
                    color: Theme.cream
                    font.family: Theme.font
                    font.pixelSize: 10 * blk.s
                    elide: Text.ElideRight
                }
                Text {
                    id: tag
                    anchors.right: parent.right
                    anchors.rightMargin: 8 * blk.s
                    anchors.verticalCenter: parent.verticalCenter
                    text: blk.copiedId === String(row.modelData.id) ? "copié" : (rowMa.containsMouse ? "copier" : "")
                    color: blk.copiedId === String(row.modelData.id) ? Theme.stateGood : Theme.faint
                    font.family: Theme.font
                    font.pixelSize: 10 * blk.s
                    font.weight: Font.DemiBold
                }
                MouseArea {
                    id: rowMa
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: { Cliphist.copyRaw(row.modelData); blk.copiedId = String(row.modelData.id); copiedTimer.restart(); }
                }
            }
        }
    }
}
