import QtQuick
import "../kit"
import "../../"
import "../../mobile"

// A question at the bottom of a page, over what it is about. A tap beside it
// is no.
Item {
    id: root
    property bool open: false
    default property alias content: card.content
    anchors.fill: parent
    z: 10
    visible: shade.opacity > 0
    enabled: root.open
    Rectangle {
        id: shade
        anchors.fill: parent; color: Theme.background; opacity: root.open ? 0.7 : 0
        Behavior on opacity { NumberAnimation { duration: Motion.fadeIn } }
        MouseArea { anchors.fill: parent; onClicked: root.open = false }
    }
    Card {
        id: card
        anchors { bottom: parent.bottom; bottomMargin: Phone.theme.px(12); horizontalCenter: parent.horizontalCenter }
        width: parent.width - 2 * Phone.theme.px(12)
        opacity: shade.opacity / 0.7
        MouseArea { parent: card; anchors.fill: parent; z: -1 }
    }
}
