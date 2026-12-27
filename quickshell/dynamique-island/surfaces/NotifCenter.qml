import QtQuick
import "../Singletons"
import "../components"

/** Centre de notifications (Super+N) : une case par appli ou par conversation, voir [[NotifGroupList]] ; toute la logique est dans Notifs. */
PillSurface {
    id: root

    mTop: 15
    mLeft: 17
    mRight: 17
    mBottom: 13
    titled: true
    implicitHeight: content.implicitHeight

    onActiveChanged: if (active) Notifs.markAllSeen()

    Column {
        id: content
        anchors.left: parent.left
        anchors.right: parent.right
        spacing: 8 * root.s

        PageHead {
            s: root.s
            title: "NOTIFICATIONS"
            info: Notifs.count > 0 ? String(Notifs.count) : ""
            action: Notifs.count > 0 ? "Tout effacer" : ""
            onActed: Notifs.clearAll()
        }
        Item {
            visible: Notifs.groups.length === 0
            width: parent.width
            height: 80 * root.s
            EmptyState {
                anchors.centerIn: parent
                s: root.s
                compact: true
                glyph: "bell"
                title: "Aucune notification"
            }
        }
        NotifGroupList {
            visible: Notifs.groups.length > 0
            width: parent.width
            s: root.s
            maxHeight: 380 * root.s
        }
    }
}
