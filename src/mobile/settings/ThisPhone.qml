import QtQuick
import QtQuick.Window
import Quickshell.Io
import "../"
import "../../"
import "../../apps/kit"
import "../../services/liveupdate.js" as L

// The phone itself, at the top of Settings: its own wallpaper, its name, and
// whether an update waits.
Item {
    id: root
    readonly property ThemeSet theme: Phone.theme
    property string model: "This phone"
    property string news: ""
    signal tapped()
    height: root.theme.px(232)
    Accessible.role: Accessible.Button
    Accessible.name: root.model + ", " + says.text
    Accessible.onPressAction: root.tapped()

    RoundClip {
        id: photo
        readonly property real reach: root.theme.px(PhoneLook.inset - PhoneLook.edge)
        x: -reach; width: parent.width + 2 * reach; height: parent.height
        radius: root.theme.px(PhoneLook.corner.card); color: PhoneLook.backdrop
        // As it hangs behind home, moved up to where most of it happens.
        Image {
            width: parent.width; height: width * 20 / 9; y: -height * 0.24
            source: PhoneLook.layer("")
            sourceSize.height: Math.ceil(height * Screen.devicePixelRatio)
            fillMode: Image.PreserveAspectCrop
            asynchronous: true
        }
        Rectangle {
            width: parent.width; height: parent.height * 0.6; anchors.bottom: parent.bottom
            gradient: Gradient { GradientStop { position: 0; color: Qt.alpha(PhoneLook.veil, 0) } GradientStop { position: 1; color: Qt.alpha(PhoneLook.veil, area.pressed ? 0.6 : 0.42) } }
        }
        Column {
            anchors { left: parent.left; leftMargin: root.theme.px(PhoneLook.inset); right: go.left; rightMargin: root.theme.px(PhoneLook.edge); bottom: parent.bottom; bottomMargin: root.theme.px(PhoneLook.pad) }
            spacing: root.theme.px(2)
            Line { width: parent.width; text: root.model; size: PhoneLook.text.card; color: PhoneLook.overPicture; maximumLineCount: 1; elide: Text.ElideRight }
            Line { id: says; width: parent.width; text: "Rime Mobile" + (root.news !== "" ? ", " + root.news : ""); size: PhoneLook.text.small; color: PhoneLook.overPicture }
        }
        Rectangle {
            id: go
            anchors { right: parent.right; bottom: parent.bottom; margins: root.theme.px(14) }
            width: root.theme.px(56); height: width; radius: width / 2; color: PhoneLook.navLit
            Symbol { anchors.centerIn: parent; glyph: "next"; size: 22; color: PhoneLook.navLitInk }
        }
    }
    MouseArea { id: area; anchors.fill: photo; onClicked: root.tapped() }

    // Both read once: the update page is where the state is followed.
    FileView { path: "/sys/firmware/devicetree/base/model"; printErrors: false; onLoaded: { const m = text().replace(/\0/g, "").trim().replace(/^Google /, ""); if (m !== "") root.model = m } }
    FileView {
        path: "/run/rime-update/state"; printErrors: false
        onLoaded: { const s = L.parseChecker(text()).state; root.news = s === "available" ? "an update is ready" : s === "none" ? "up to date" : "" }
    }
}
