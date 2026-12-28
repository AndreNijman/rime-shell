import QtQuick
import "../"
import "../../"
import "../../services"
import "../../apps/kit"

// The faces the watch can wear, as pictures. The one it has wears a ring.
Column {
    id: root
    readonly property ThemeSet theme: Phone.theme
    readonly property var watch: WatchService
    readonly property var chosen: root.watch.faces.find(f => f.id === root.watch.face) ?? null
    width: parent ? parent.width : 0

    Section { width: parent.width; text: "Watch face" }
    Item { width: 1; height: root.theme.px(6) }
    Grid {
        id: grid
        width: parent.width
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
                    border { width: root.theme.px(3); color: face.picked ? PhoneLook.appAccent : "transparent" }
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
                Line {
                    id: name
                    anchors.bottom: parent.bottom; width: parent.width
                    horizontalAlignment: Text.AlignHCenter; elide: Text.ElideRight
                    text: face.label; size: 14.5; quiet: !face.picked; wrapMode: Text.NoWrap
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
