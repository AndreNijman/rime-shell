import QtQuick
import "../../"
import "../../mobile"

// Many apps on one card: only the rows on the screen are made, each with its
// part of the card behind it.
ListView {
    id: root
    signal picked(var app)
    readonly property bool up: root.verticalLayoutDirection === ListView.BottomToTop
    clip: true
    boundsBehavior: Flickable.StopAtBounds
    delegate: Item {
        id: place
        required property var modelData
        required property int index
        // Upwards, the first in the list is the last on the card.
        readonly property bool opening: place.index === (root.up ? root.count - 1 : 0)
        readonly property bool closing: place.index === (root.up ? 0 : root.count - 1)
        readonly property int above: place.opening ? Phone.theme.px(PhoneLook.tight) : 0
        width: root.width; height: above + row.height + (place.closing ? Phone.theme.px(PhoneLook.tight) : 0)
        Rectangle {
            readonly property int round: Phone.theme.px(PhoneLook.corner.group)
            x: Phone.theme.px(PhoneLook.edge); width: parent.width - 2 * x; height: parent.height; color: PhoneLook.pageRaised
            topLeftRadius: place.opening ? round : 0; topRightRadius: topLeftRadius
            bottomLeftRadius: place.closing ? round : 0; bottomRightRadius: bottomLeftRadius
        }
        AppRow {
            id: row
            x: Phone.theme.px(PhoneLook.inset); y: place.above; width: parent.width - 2 * x
            app: place.modelData; first: place.opening
            onTapped: root.picked(place.modelData)
        }
    }
}
