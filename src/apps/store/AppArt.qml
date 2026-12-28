import QtQuick
import "../../"
import "../../mobile"

// An app's icon in the shape its maker gave it, or its first letter on a tile
// as the phone's home screen shows it. One that is on the phone already is
// drawn from its own launcher.
Item {
    id: root
    property var app: null
    readonly property var entry: root.app && root.app.icon === "" && (root.app["with"] || root.app.kind === "android") ? Store.entry(root.app) : null
    AppIcon { anchors.fill: parent; entry: root.entry; fallback: root.app ? root.app.name : ""; visible: picture.status !== Image.Ready; behind: PhoneLook.page }
    Image {
        id: picture
        readonly property string at: root.app ? root.app.icon : ""
        anchors.fill: parent
        source: at === "" ? "" : at.startsWith("/") ? "file://" + at : at
        sourceSize: Qt.size(128, 128)
        smooth: true; mipmap: true
        asynchronous: true
        fillMode: Image.PreserveAspectFit
    }
}
