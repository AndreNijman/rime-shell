import QtQuick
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
    height: root.theme.px(136)
    Accessible.role: Accessible.Button
    Accessible.name: root.model + ", Rime" + (root.news !== "" ? ", " + root.news : "")
    Accessible.onPressAction: root.tapped()

    opacity: area.pressed ? 0.7 : 1
    Rectangle {
        id: glass
        x: root.theme.px(1); y: root.theme.px(6); width: root.theme.px(72); height: root.theme.px(118)
        radius: root.theme.px(PhoneLook.corner.control); color: PhoneLook.pageHigh
        RoundClip {
            anchors { fill: parent; margins: root.theme.px(3) }
            radius: root.theme.px(11); color: PhoneLook.backdrop
            Image {
                anchors.fill: parent
                source: PhoneLook.layer("")
                sourceSize.height: 360
                fillMode: Image.PreserveAspectCrop; horizontalAlignment: Image.AlignRight
                asynchronous: true
            }
        }
    }
    Column {
        anchors { left: glass.right; leftMargin: root.theme.px(20); right: parent.right; verticalCenter: glass.verticalCenter }
        spacing: root.theme.px(2)
        Line { width: parent.width; text: root.model; size: PhoneLook.text.title; weight: 700; maximumLineCount: 1; elide: Text.ElideRight }
        Row {
            spacing: root.theme.px(8)
            Drift { width: root.theme.px(18); ink: PhoneLook.appAccent; anchors.verticalCenter: parent.verticalCenter }
            Line { text: "Rime"; size: PhoneLook.text.plain; quiet: true }
        }
        Line { visible: text !== ""; width: parent.width; text: root.news; size: PhoneLook.text.plain; quiet: true }
    }
    MouseArea { id: area; anchors.fill: parent; onClicked: root.tapped() }

    // Both read once: the update page is where the state is followed.
    FileView { path: "/sys/firmware/devicetree/base/model"; printErrors: false; onLoaded: { const m = text().replace(/\0/g, "").trim().replace(/^Google /, ""); if (m !== "") root.model = m } }
    FileView {
        path: "/run/rime-update/state"; printErrors: false
        onLoaded: { const s = L.parseChecker(text()).state; root.news = s === "available" ? "An update is ready" : s === "none" ? "Up to date" : "" }
    }
}
