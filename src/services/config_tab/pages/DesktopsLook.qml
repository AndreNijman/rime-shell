import QtQuick
import "../../../"
import "../../../components/config"

// Desktops in the new look (SettingsLook). `page` is DesktopsPage: it reads
// the catalogue and runs the installs, one at a time.
Column {
    id: root
    width: parent ? parent.width : 0
    property var page: null
    readonly property var list: root.page ? root.page.desktops : []
    readonly property bool read: root.page ? root.page.catalogueRead : false
    readonly property string busyId: root.page ? root.page.busyId : ""

    CfgSection {
        title: ""
        shown: root.read && root.list.length === 0
        CfgRow { art: "desks"; label: "No other desktops here"; description: "This version of Rime does not offer any." }
    }
    CfgSection {
        title: "Choose at the login screen"
        note: "Rime's own sessions always stay. Adding or removing a desktop asks for your password and usually counts from the next restart."
        shown: root.list.length > 0
        Repeater {
            model: root.list
            delegate: CfgRow {
                id: row
                required property var modelData
                readonly property bool busy: root.busyId === modelData.id
                readonly property bool here: modelData.inSystem
                readonly property var result: root.page.results[modelData.id] || null
                art: "desks"
                tone: row.result && row.result.failed && !row.busy ? "bad" : ""
                label: modelData.title
                plainText: true
                status: row.busy || !row.result ? "" : row.result.status
                statusTone: row.result && row.result.failed ? "bad" : "dim"
                description: row.busy ? (root.page.busyVerb === "install" ? "Installing. This can take a while, and you can keep working." : "Removing…")
                    : row.result ? row.result.line
                    : [modelData.summary, root.page.sizeText(modelData.id), row.here ? "" : root.page.floorText(modelData.id)]
                        .filter(s => s !== "").map(s => s.replace(/\.$/, "") + ".").join(" ")
                CfgButton {
                    label: row.busy ? (root.page.busyVerb === "install" ? "Installing…" : "Removing…") : row.here ? "Remove" : "Install"
                    art: row.busy ? "up" : ""
                    turning: row.busy
                    variant: row.here ? "danger" : "default"
                    enabled: root.busyId === ""
                    onClicked: root.page.run(row.here ? "remove" : "install", row.modelData.id)
                }
            }
        }
    }
}
