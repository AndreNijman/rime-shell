import QtQuick
import "../kit"
import "../../"
import "../../mobile"

// One app worth having: its own screenshot from edge to edge, then the app. It
// stands `side` inside the page, and its picture starts at the page's top.
Item {
    id: root
    property var app: null
    property var shot: null             // { url, width, height }, the sizes 0 when nobody said
    property real side: 0
    // A wide one is shown whole; a tall one, as much of its top as leaves room for the app.
    readonly property real tall: Math.min(Phone.theme.px(300), picture.shape > 1 ? Math.round((root.width + 2 * root.side) / picture.shape) : Phone.theme.px(300))
    signal tapped()
    signal lost()                       // there is no such picture after all

    height: root.tall + row.height + Phone.theme.px(8)
    Shot {
        id: picture
        x: -root.side; width: root.width + 2 * root.side; height: root.tall
        shot: root.shot
        onStatusChanged: if (status === Image.Error) root.lost()
        MouseArea { anchors.fill: parent; onClicked: root.tapped() }
    }
    Rectangle { x: -root.side; y: root.tall - 1; width: root.width + 2 * root.side; height: 1; color: PhoneLook.pageDivider }
    AppRow { id: row; y: root.tall + Phone.theme.px(8); width: parent.width; app: root.app; cover: true; first: true; onTapped: root.tapped() }
}
