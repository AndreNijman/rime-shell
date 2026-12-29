import QtQuick
import "../../kit"
import "../"
import "../../../"
import "../../../mobile"
import "../photos.js" as Pics

// Which folders go to Google Photos.
AppPage {
    id: root
    property var app: null
    readonly property var backup: root.app ? root.app.backup : null
    // The ones that never do are not a choice.
    readonly property var folders: (root.app ? root.app.library.folders : []).filter(f => !/^(Darkroom|From Google Photos)$/.test(f.name))
    title: "Folders to back up"
    Group {
        id: all
        width: parent.width
        Repeater {
            model: root.folders
            SwitchRow {
                required property var modelData
                width: all.width; label: modelData.name; detail: Pics.many(modelData.count, "picture", "pictures")
                on: root.backup !== null && !root.backup.settings.skip.some(s => modelData.path === s || modelData.path.startsWith(s + "/"))
                onTapped: root.backup.skip(modelData.path, on)
            }
        }
    }
    Note { width: parent.width; topPadding: root.theme.px(PhoneLook.edge); text: "Turning a folder off doesn't take what was sent out of Google Photos." }
}
