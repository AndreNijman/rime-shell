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
        anchors.fill: parent; color: PhoneLook.veil; opacity: root.open ? 0.6 : 0
        Behavior on opacity { NumberAnimation { duration: Motion.fadeIn } }
        MouseArea { anchors.fill: parent; onClicked: root.open = false }
    }
    Card {
        id: card
        spacing: Phone.theme.px(PhoneLook.gap)
        anchors { bottom: parent.bottom; bottomMargin: Phone.theme.px(PhoneLook.tight) - Motion.travel(Phone.theme.px(40)) * (1 - shade.opacity / 0.6) }
        x: Phone.theme.px(PhoneLook.inset); width: parent.width - 2 * x
        opacity: shade.opacity / 0.6
        MouseArea { parent: card; x: -card.reach; width: parent.width + 2 * card.reach; height: parent.height; z: -1 }
    }
}
