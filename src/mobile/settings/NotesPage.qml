import QtQuick
import "../"
import "../../"
import "../../apps/kit"
import "../../services"

// What the update changes, or the latest releases when there is none to come.
// Already on the phone (ReleaseNotesService), so it opens without a network.
Column {
    id: root
    width: parent ? parent.width : 0
    Component.onCompleted: ReleaseNotesService.look(UpdateStateService.whatsNew?.url ?? ReleaseNotesService.site)

    SetNote { visible: !ReleaseNotesService.ready; text: "The notes aren't here yet. They show up by themselves as soon as they can be fetched." }
    Repeater {
        model: ReleaseNotesService.page()
        Column {
            id: row
            required property var modelData
            width: root.width
            topPadding: Phone.theme.px(row.modelData.type === "change" ? 12 : row.modelData.first ? 4 : 28)
            Line {
                width: parent.width; visible: row.modelData.type === "release"; quiet: true; size: 14.5
                text: row.modelData.date !== "" ? "Rime " + row.modelData.id + ", " + row.modelData.date : "Rime " + row.modelData.id
            }
            Line { width: parent.width; text: row.modelData.title; size: row.modelData.type === "release" ? 22 : 17; quiet: row.modelData.type === "kind" }
            Line { width: parent.width; visible: text !== ""; text: row.modelData.summary; quiet: true; size: 14.5; lineHeight: 1.12 }
        }
    }
}
