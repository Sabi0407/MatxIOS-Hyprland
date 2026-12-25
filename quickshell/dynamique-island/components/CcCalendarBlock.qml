import QtQuick
import Quickshell
import "../Singletons"

// Bloc « Calendrier » du centre de contrôle (type « cal » de CcLayout) : jour, date, férié ou prochain événement, météo ; un clic ouvre le calendrier.
Rectangle {
    id: calBlk
    /** L'île (Pill) : donnée par chaque utilisation (host: pill). */
    property var host: null
    /** L'horloge de l'île (Pill.clock). */
    property var clockSrc: null
    readonly property date nowD: { void calBlk.clockSrc.hhmm; return new Date(); }
    readonly property string key: Holidays.keyOf(nowD)
    readonly property var evs: Events.upcoming(calBlk.clockSrc.now)
    readonly property string ferie: Holidays.ferie(key)
    readonly property var loc: Qt.locale("fr_FR")
    readonly property real tileW: 54 * host.s
    width: parent ? parent.width : 0
    height: parent ? parent.height : 0
    radius: Ui.shape(20) * host.s
    color: Ui.material ? Qt.alpha(Theme.cream, calMa.containsMouse ? 0.10 : 0.07)
         : (Ui.liquid ? (calMa.containsMouse ? Ui.tileOffHover : Ui.tileOff) : Ui.slab(0.55))
    border.width: Ui.flat ? 0 : 1
    border.color: Ui.liquid ? Ui.tileEdge : Theme.frameBorder
    Behavior on color { ColorAnimation { duration: Motion.fast } }
    clip: true

    MouseArea {
        id: calMa
        anchors.fill: parent
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        onClicked: host.requestSurface("calendar")
    }
    // Jour : mois en petit, numéro en gros
    Rectangle {
        id: calDay
        anchors.left: parent.left; anchors.leftMargin: 14 * host.s
        anchors.verticalCenter: parent.verticalCenter
        width: calBlk.tileW; height: Math.min(calBlk.tileW, parent.height - 20 * host.s); radius: Ui.shape(14) * host.s
        color: Qt.alpha(Theme.vermLit, 0.18)
        Column {
            anchors.centerIn: parent
            spacing: -1 * host.s
            Text {
                anchors.horizontalCenter: parent.horizontalCenter
                text: calBlk.loc.monthName(calBlk.nowD.getMonth(), Locale.ShortFormat).replace(".", "").toUpperCase()
                color: Theme.vermLit
                font.family: Theme.font; font.pixelSize: 10 * host.s; font.weight: Font.Bold
                font.letterSpacing: 0.8 * host.s
            }
            Text {
                anchors.horizontalCenter: parent.horizontalCenter
                text: calBlk.nowD.getDate()
                color: Theme.cream
                font.family: Theme.font; font.pixelSize: 22 * host.s; font.weight: Font.Bold
                font.features: { "tnum": 1 }
            }
        }
    }
    Component.onCompleted: Weather.needed = true
    // Météo du moment : pictogramme et température, à droite du texte
    Row {
        id: calWx
        visible: Weather.ready
        anchors.right: calChevron.left; anchors.rightMargin: 8 * host.s
        anchors.verticalCenter: parent.verticalCenter
        spacing: 5 * host.s
        GlyphIcon {
            anchors.verticalCenter: parent.verticalCenter
            width: 16 * host.s; height: width
            name: Weather.glyphFor(Weather.codeNow, Weather.isDay)
            color: Theme.vermLit; stroke: 1.9
        }
        Text {
            anchors.verticalCenter: parent.verticalCenter
            text: Weather.tempNow + "°"
            color: Theme.cream
            font.family: Theme.font; font.pixelSize: 15 * host.s; font.weight: Font.DemiBold
            font.features: { "tnum": 1 }
        }
    }
    Column {
        anchors.left: calDay.right; anchors.leftMargin: 12 * host.s
        anchors.right: calWx.visible ? calWx.left : calChevron.left; anchors.rightMargin: 8 * host.s
        anchors.verticalCenter: parent.verticalCenter
        spacing: 2 * host.s
        Text {
            width: parent.width; elide: Text.ElideRight
            text: "Calendrier"
            color: Theme.cream
            font.family: Theme.font; font.pixelSize: 11.5 * host.s; font.weight: Font.DemiBold
        }
        Text {
            width: parent.width; elide: Text.ElideRight
            text: { var d = calBlk.loc.toString(calBlk.nowD, "dddd d MMMM"); return d.charAt(0).toUpperCase() + d.slice(1); }
            color: Theme.dim
            font.family: Theme.font; font.pixelSize: 10.5 * host.s
        }
        Text {
            width: parent.width; elide: Text.ElideRight
            text: calBlk.ferie !== "" ? calBlk.ferie
                : (calBlk.evs.length > 0 ? ((calBlk.evs[0].time ? calBlk.evs[0].time + " · " : "") + (calBlk.evs[0].text || "")
                    + (calBlk.evs.length > 1 ? "  +" + (calBlk.evs.length - 1) : ""))
                : "Rien de prévu")
            color: (calBlk.ferie !== "" || calBlk.evs.length > 0) ? Theme.vermLit : Theme.faint
            font.family: Theme.font; font.pixelSize: 10.5 * host.s; font.weight: Font.Medium
        }
    }
    GlyphIcon {
        id: calChevron
        anchors.right: parent.right; anchors.rightMargin: 12 * host.s
        anchors.verticalCenter: parent.verticalCenter
        width: 14 * host.s; height: width; name: "chevron-right"; stroke: 2
        color: calMa.containsMouse ? Theme.cream : Theme.subtle
    }
}
