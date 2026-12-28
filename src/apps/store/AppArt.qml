import QtQuick
import "../../"
import "../../mobile"

// An app's icon, as the phone's home screen shows it: on a tile, or its first
// letter. One that is on the phone already is drawn from its own launcher.
Item {
    id: root
    property var app: null
    readonly property var entry: root.app && root.app.icon === "" && (root.app["with"] || root.app.kind === "android") ? Store.entry(root.app) : null
    AppIcon { anchors.fill: parent; entry: root.entry; fallback: root.app ? root.app.name : ""; visible: picture.status !== Image.Ready }
    Rectangle { anchors.fill: parent; visible: picture.status === Image.Ready; radius: width * 0.33; color: PhoneLook.pageRaised }
    AppPicture { id: picture; app: root.app; anchors.centerIn: parent; width: Math.round(root.width * 0.76); height: width }
}
