import QtQuick
import "../Singletons"

/**
 * Lien saturé : débit total puis les plus gros consommateurs
 * ("Brave 5,1 · qBittorrent 2,0 · Autres 1,1"), le premier en clair.
 * Masquée pendant un partage d'écran.
 */
Capsule {
    id: nb

    shown: NetHogs.show && !ScreenShare.active
    width: row.implicitWidth + 18 * s

    Row {
        id: row
        anchors.centerIn: parent
        spacing: 7 * nb.s
        GlyphIcon {
            anchors.verticalCenter: parent.verticalCenter
            width: 12 * nb.s
            height: 12 * nb.s
            name: "waves"
            color: Theme.stateMid
            stroke: 1.9
        }
        Text {
            anchors.verticalCenter: parent.verticalCenter
            text: NetHogs.fmt(NetHogs.bps)
            color: Theme.cream
            font.family: Theme.font
            font.pixelSize: 11 * nb.s
            font.weight: Font.DemiBold
            font.features: { "tnum": 1 }
        }
        Rectangle { anchors.verticalCenter: parent.verticalCenter; width: 1; height: 12 * nb.s; color: Ui.flat ? "transparent" : Theme.hair }
        Repeater {
            model: NetHogs.shown
            delegate: Text {
                required property var modelData
                required property int index
                anchors.verticalCenter: parent.verticalCenter
                text: (index > 0 ? "· " : "") + modelData[0] + " " + (modelData[1] / 1048576).toFixed(1).replace(".", ",")
                color: index === 0 ? Theme.cream : Theme.subtle
                font.family: Theme.font
                font.pixelSize: 10.5 * nb.s
                font.weight: index === 0 ? Font.DemiBold : Font.Normal
                font.features: { "tnum": 1 }
            }
        }
    }
}
