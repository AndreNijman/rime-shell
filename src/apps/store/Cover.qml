import QtQuick
import "../kit"
import "../../"
import "../../mobile"

// One app worth having: its own screenshot from edge to edge, and the page laid
// over it with round corners, starting with the app. It stands `side` inside
// the page, and its picture starts at the page's top.
Item {
    id: root
    property var app: null
    property var shot: null             // { url, width, height }, the sizes 0 when nobody said
    property real side: 0
    property real gone: 0               // how far the page has scrolled: the picture goes half as fast
    readonly property int over: Phone.theme.px(PhoneLook.corner.card)
    // A wide one is shown whole; a tall one, as much of its top as leaves room for the app.
    readonly property real tall: Math.min(Phone.theme.px(290), picture.shape > 1 ? Math.round((root.width + 2 * root.side) / picture.shape) : Phone.theme.px(290))
    signal tapped()
    signal lost()                       // there is no such picture after all

    height: root.tall + root.over / 2 + row.height
    Item {
        x: -root.side; width: root.width + 2 * root.side; height: root.tall + root.over; clip: true
        Shot {
            id: picture
            y: Math.max(0, root.gone) / 2; width: parent.width; height: parent.height
            shot: root.shot
            onStatusChanged: if (status === Image.Error) root.lost()
            MouseArea { anchors.fill: parent; onClicked: root.tapped() }
        }
    }
    Rectangle { x: -root.side; y: root.tall; width: root.width + 2 * root.side; height: parent.height - y; topLeftRadius: root.over; topRightRadius: root.over; color: PhoneLook.page }
    AppRow { id: row; y: root.tall + root.over / 2; width: parent.width; app: root.app; cover: true; onTapped: root.tapped() }
}
