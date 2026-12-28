import QtQuick
import "../"
import "../../"
import "../../services"

// The faces the watch can wear, as pictures. The one it has wears a ring.
Column {
    id: root
    readonly property ThemeSet theme: Phone.theme
    readonly property var watch: WatchService
    readonly property var chosen: root.watch.faces.find(f => f.id === root.watch.face) ?? null
    width: parent ? parent.width : 0
    topPadding: root.theme.px(6); bottomPadding: root.theme.px(10)

    Text {
        x: root.theme.px(18); bottomPadding: root.theme.px(10)
        text: "Watch face"; color: Theme.textPrimary
        font.family: PhoneLook.font; font.pixelSize: root.theme.fs(16)
    }
    Grid {
        id: grid
        x: root.theme.px(18); width: parent.width - 2 * x
        columns: 3; spacing: root.theme.px(10)
        Repeater {
            model: root.watch.faces
            Item {
                id: face
                required property var modelData
                readonly property string label: modelData.name
                readonly property bool picked: modelData.id === root.watch.face
                width: (grid.width - 2 * grid.spacing) / 3; height: width + name.implicitHeight + root.theme.px(6)
                Accessible.role: Accessible.RadioButton
                Accessible.name: face.label
                Accessible.checked: face.picked
                Accessible.onPressAction: root.watch.setFace(face.modelData.id)
                Rectangle {
                    width: parent.width; height: width; radius: width / 2
                    color: "transparent"
                    border { width: root.theme.px(3); color: face.picked ? Theme.active : "transparent" }
                    scale: area.pressed ? 0.95 : 1
                    Behavior on scale { NumberAnimation { duration: Motion.pressIn } }
                    Image {
                        anchors { fill: parent; margins: root.theme.px(6) }
                        // A face this phone has no picture of is still there to choose, by its name.
                        source: /^[a-z]+$/.test(face.modelData.id) ? Qt.resolvedUrl("watch-faces/" + face.modelData.id + ".png") : ""
                        sourceSize { width: 320; height: 320 }
                        smooth: true; mipmap: true; asynchronous: true
                    }
                }
                Text {
                    id: name
                    anchors.bottom: parent.bottom; width: parent.width
                    horizontalAlignment: Text.AlignHCenter; elide: Text.ElideRight
                    text: face.label; textFormat: Text.PlainText
                    color: face.picked ? Theme.textPrimary : Theme.textSecondary
                    font.family: PhoneLook.font; font.pixelSize: root.theme.fs(13)
                }
                MouseArea { id: area; anchors.fill: parent; onClicked: root.watch.setFace(face.modelData.id) }
            }
        }
    }
    SetNote {
        wrong: root.watch.faceFailed
        text: root.watch.faceChanging ? "Sending it to the watch"
            : root.watch.faceFailed ? "The watch did not take it. Try again."
            : root.chosen && !root.watch.faceShown ? "On the watch, hold your finger on the face and choose " + root.chosen.name + "."
            : ""
    }
}
