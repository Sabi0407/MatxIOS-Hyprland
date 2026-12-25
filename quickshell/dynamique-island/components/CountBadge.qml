import QtQuick
import "../Singletons"

/**
 * Pastille de compteur (dock, menu Arch…) : le nombre est centré sur son dessin réel, et non sur la boîte du texte qui
 * garde la place des jambages, d'où des chiffres qui paraissaient décalés (22/12/2026). Au-delà de 99 : « 99+ ».
 * `count` : nombre (cachée à 0) ; `ink` : couleur du chiffre ; `h` : hauteur ; `px` : taille du chiffre.
 */
Rectangle {
    id: b
    property int count: 0
    property color ink: Theme.cardBot
    property real h: 16
    property real px: 10.5
    readonly property string label: count > 99 ? "99+" : String(count)
    visible: count > 0
    height: b.h
    width: Math.max(b.h, Math.ceil(tm.tightBoundingRect.width) + b.h * 0.55)
    radius: height / 2
    color: Theme.vermLit
    Text {
        id: t
        text: b.label
        color: b.ink
        font.family: Theme.font
        font.pixelSize: b.px
        font.weight: Font.Bold
        x: Math.round((b.width - tm.tightBoundingRect.width) / 2 - tm.tightBoundingRect.x)
        y: Math.round(b.height / 2 - (tm.tightBoundingRect.y + tm.tightBoundingRect.height / 2) - fm.ascent)
    }
    TextMetrics { id: tm; font: t.font; text: t.text }
    FontMetrics { id: fm; font: t.font }
}
