import QtQuick
import "../../kit"
import "../"
import "../../../"
import "../../../mobile"
import "../../../services"
import "../calendar.js" as Cal

AppPage {
    id: root
    property var app: null
    title: "Add a calendar"
    Item { width: 1; height: root.theme.px(14) }
    Repeater {
        id: kinds
        model: [
            { kind: "google", label: "Google", detail: "" },
            { kind: "icloud", label: "iCloud", detail: "" },
            { kind: "fastmail", label: "Fastmail", detail: "" },
            { kind: "caldav", label: "Another server", detail: "Nextcloud, or any other with CalDAV" },
            { kind: "link", label: "A link", detail: "A calendar somebody publishes, to read only" },
            { kind: "phone", label: "On this phone", detail: "" }
        ]
        RuledRow {
            required property var modelData
            required property int index
            width: parent.width; tall: 68; leads: true; under: index === kinds.count - 1
            text: modelData.label; detail: modelData.detail
            onTapped: root.app.go("AccountPage", { kind: modelData.kind })
        }
    }
}
