import QtQuick
import "../../"
import "../../mobile"

// Many apps, from one edge of the page to the other: only the rows on the
// screen are made.
ListView {
    id: root
    property real side: Phone.theme.px(PhoneLook.margin)
    signal picked(var app)
    clip: true
    boundsBehavior: Flickable.StopAtBounds
    delegate: Item {
        id: place
        required property var modelData
        required property int index
        width: root.width; height: row.height
        AppRow {
            id: row
            x: root.side; width: parent.width - 2 * x; app: place.modelData
            // Upwards, the first in the list is the last on the page.
            first: place.index === (root.verticalLayoutDirection === ListView.BottomToTop ? root.count - 1 : 0)
            onTapped: root.picked(place.modelData)
        }
    }
}
