import QtQuick
import "../Singletons"

/**
 * Retour de survol Material Design 3 d'une capsule ou d'une carte : couche d'état (8 % de la
 * couleur du contenu tant qu'on survole, aux coins arrondis du parent) + ondulation (« ripple »)
 * qui part du point d'entrée du curseur, s'étend jusqu'au coin le plus éloigné et s'estompe.
 * Invisible hors Material (le verre liquide a son balayage lumineux).
 *
 * À poser comme enfant du Rectangle arrondi (déclaré avant le contenu, donc sous lui) ;
 * appeler `play(x, y)` quand le survol commence, `hovered` suit l'état du survol.
 * L'ondulation est rognée à un rectangle reculé de 0,29 × le rayon : ses coins touchent exactement
 * l'arrondi du parent, rien ne dépasse.
 */
Item {
    id: mr

    property real radius: parent && parent.radius ? parent.radius : 0
    property real topLeftRadius: radius
    property real topRightRadius: radius
    property bool hovered: false
    /** Opacité de la couche d'état au survol. 0 sur les grandes surfaces en noir profond : elle les éclaircissait (#090a0b → #1f2021). */
    property real stateAlpha: 0.10
    property point origin: Qt.point(width / 2, height / 2)
    property real p: 0

    anchors.fill: parent
    visible: Ui.material && width > 8

    function play(x, y) {
        if (!Ui.material) return;
        origin = Qt.point(x, y);
        anim.restart();
    }
    NumberAnimation { id: anim; target: mr; property: "p"; from: 0; to: 1; duration: Motion.ms(900); easing.type: Easing.OutQuint }

    // Couche d'état : même forme que le parent.
    Rectangle {
        anchors.fill: parent
        radius: mr.radius
        topLeftRadius: mr.topLeftRadius
        topRightRadius: mr.topRightRadius
        color: Qt.alpha(Theme.cream, mr.hovered ? mr.stateAlpha : 0)
        Behavior on color { ColorAnimation { duration: Motion.fast } }
    }
    // Ondulation, rognée à la zone intérieure (le rayon des coins en moins : rien ne sort des arrondis).
    Item {
        id: clipBox
        anchors.fill: parent
        anchors.margins: mr.radius * 0.29
        clip: true
        Rectangle {
            id: dot
            readonly property real maxD: 2 * Math.sqrt(mr.width * mr.width + mr.height * mr.height)
            width: maxD * mr.p
            height: width
            radius: width / 2
            x: mr.origin.x - clipBox.anchors.margins - width / 2
            y: mr.origin.y - clipBox.anchors.margins - height / 2
            color: Qt.alpha(Theme.vermLit, 0.38)
            opacity: mr.p > 0 && mr.p < 1 ? 1 - mr.p * mr.p : 0
        }
    }
}
