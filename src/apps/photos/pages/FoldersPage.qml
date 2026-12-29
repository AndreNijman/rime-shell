import QtQuick
import "../../kit"
import "../"
import "../../../"
import "../../../mobile"
import "../photos.js" as Pics

// The folders pictures are in, each with its newest one.
AppPage {
    id: root
    property var app: null
    title: "Folders"
    backable: false
    Pairs {
        Repeater {
            model: root.app ? root.app.library.folders : []
            Item {
                id: one
                required property var modelData
                width: parent.each; height: width + words.height + root.theme.px(PhoneLook.gap)
                Accessible.role: Accessible.Button; Accessible.name: one.modelData.name
                scale: touch.pressed && !Motion.reduced ? 0.97 : 1
                Behavior on scale { Soft { duration: Motion.softLift } }
                Tile { width: parent.width; height: width; corner: root.theme.px(PhoneLook.corner.inner); enabled: false
                       one: ({ path: one.modelData.cover, changed: one.modelData.changed, seconds: -1, raw: false }) }
                Column {
                    id: words
                    y: parent.width + root.theme.px(PhoneLook.gap); x: root.theme.px(PhoneLook.tight); width: parent.width - 2 * x
                    Line { width: parent.width; text: one.modelData.name; elide: Text.ElideRight; wrapMode: Text.NoWrap }
                    Line { width: parent.width; text: Pics.many(one.modelData.count, "picture", "pictures"); quiet: true; size: PhoneLook.text.small }
                }
                MouseArea { id: touch; anchors.fill: parent; onClicked: root.app.go("FolderPage", { folder: one.modelData.path, title: one.modelData.name }) }
            }
        }
    }
    bar: Item { width: 1; height: 1 }
    component Pairs: Flow {
        readonly property real each: Math.floor((width - spacing) / 2)
        x: -root.theme.px(PhoneLook.inset - PhoneLook.edge); width: parent.width - 2 * x
        spacing: root.theme.px(PhoneLook.gap)
    }
}
