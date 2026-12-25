import QtQuick
import "../Singletons"

/**
 * Bouton pilule de la fenêtre Réglages. `primary` : rempli de l'accent
 * (action principale de la ligne) ; sinon contour discret. Grisé et inerte
 * quand `enabled` est faux.
 */
Rectangle {
    id: btn

    property string label: ""
    property string icon: ""
    property bool primary: false
    /** Action destructive : contour et texte rouge doux, plein au survol. */
    property bool danger: false
    /** Action en cours : petit cercle qui tourne, clic ignoré. */
    property bool busy: false
    signal clicked()

    implicitWidth: row.implicitWidth + 26
    implicitHeight: 30
    width: implicitWidth
    height: implicitHeight
    radius: height / 2
    transform: PressScale { item: btn; pressed: area.pressed }
    opacity: btn.enabled ? 1 : 0.4
    readonly property color dangerCol: "#e5645a"
    color: btn.primary
        ? (area.containsMouse && btn.enabled ? Qt.lighter(Ui.activeFill, 1.12) : Ui.activeFill)
        : (btn.danger ? (area.containsMouse && btn.enabled ? Qt.alpha(btn.dangerCol, 0.30) : (Ui.material ? Qt.alpha(btn.dangerCol, 0.14) : "transparent"))
        : (Ui.material ? (area.containsMouse && btn.enabled ? Ui.tonalHover : Ui.tonal)
                       : (area.containsMouse && btn.enabled ? Theme.frameBg : "transparent")))
    border.width: (btn.primary || Ui.material) ? 0 : 1
    border.color: btn.danger ? Qt.alpha(btn.dangerCol, 0.55) : "transparent"
    Behavior on color { ColorAnimation { duration: Motion.fast } }

    Ripple { id: rip; radius: btn.radius; color: Qt.alpha(btn.primary ? Ui.activeText : Theme.cream, 0.2) }

    Row {
        id: row
        anchors.centerIn: parent
        spacing: 6

        Item {
            visible: btn.busy
            anchors.verticalCenter: parent.verticalCenter
            width: 13
            height: 13
            Rectangle {
                anchors.fill: parent
                radius: 8
                color: "transparent"
                border.width: 2
                border.color: Qt.alpha(btn.primary ? Theme.cardBot : Theme.cream, 0.3)
            }
            Rectangle {
                width: 4; height: 4; radius: 2
                x: 4.5; y: 0
                color: btn.primary ? Ui.activeText : Theme.cream
            }
            RotationAnimator on rotation { running: btn.busy; from: 0; to: 360; duration: Motion.ms(800); loops: Animation.Infinite }
        }
        GlyphIcon {
            visible: btn.icon.length > 0 && !btn.busy
            anchors.verticalCenter: parent.verticalCenter
            width: 13
            height: 13
            name: btn.icon
            color: btn.primary ? Ui.activeText : (btn.danger ? btn.dangerCol : Theme.cream)
            stroke: 2
        }
        Text {
            visible: btn.label.length > 0
            anchors.verticalCenter: parent.verticalCenter
            text: btn.label
            color: btn.primary ? Ui.activeText : (btn.danger ? btn.dangerCol : Theme.cream)
            font.family: Theme.fontUi
            font.pixelSize: 11
            font.weight: Font.DemiBold
        }
    }

    MouseArea {
        id: area
        anchors.fill: parent
        hoverEnabled: true
        enabled: btn.enabled && !btn.busy
        cursorShape: Qt.PointingHandCursor
        onPressed: (m) => rip.start(m.x, m.y)
        onClicked: btn.clicked()
    }
}
