import QtQuick
import "../../"
import "../../mobile"

// An app's icon: Rime's own for what came with Rime, and any other in its
// maker's colours, set inside the same ground, or its first letter. One that is
// on the phone already is drawn from its own launcher.
Item {
    id: root
    property var app: null
    property color ground: PhoneLook.pageHigh
    readonly property var entry: root.app && root.app.icon === "" && (root.app["with"] || root.app.kind === "android") ? Store.entry(root.app) : null
    readonly property bool lettered: picture.status !== Image.Ready
    Rectangle { anchors.fill: parent; visible: !root.lettered; radius: width * 0.3; color: root.ground }
    AppIcon { anchors.fill: parent; entry: root.entry; fallback: root.app ? root.app.name : ""; visible: root.lettered }
    Image {
        id: picture
        readonly property string at: root.app ? root.app.icon : ""
        anchors.centerIn: parent
        width: Math.round(parent.width * 0.74); height: width
        source: at === "" ? "" : at.startsWith("/") ? "file://" + at : at
        sourceSize: Qt.size(128, 128)
        smooth: true; mipmap: true
        asynchronous: true
        fillMode: Image.PreserveAspectFit
    }
}
