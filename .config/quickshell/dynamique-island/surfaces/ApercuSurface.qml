pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import "../Singletons"
import "../components"

/**
 * 撮 APERÇU DE CAPTURE (centre de l'île) : après une capture (Shot), l'île s'agrandit et montre la carte ShotCard
 * (vignette, infos, Annoter, Copier, Texte, Flouter, Épingler, Supprimer). S'ouvre toute seule (Barre fine) et se
 * referme avec Shot (délai réglable dans Réglages › Captures, gelé tant qu'on survole la carte). Actions : island-shot.sh via Shot.
 */
SettingsSurface {
    id: root

    backSurface: ""
    implicitHeight: content.implicitHeight

    HoverHandler { onHoveredChanged: Shot.hovered = hovered }

    Column {
        id: content
        anchors.top: parent.top
        anchors.left: parent.left
        anchors.right: parent.right
        spacing: 0

        SettingsHeader {
            s: root.s
            title: "CAPTURE"
            showBack: false
            showIcon: false
        }

        Item { width: 1; height: 8 * root.s }

        ShotCard {
            x: 8 * root.s
            width: parent.width - 16 * root.s
            s: root.s
        }

        Item { width: 1; height: 8 * root.s }
    }
}
