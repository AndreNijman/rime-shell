import QtQuick
import "../../"
import "../../mobile"
import "../../mobile/settings"
import "../../services"
import "../clock"

// Where the readings come from, and which of this person's computers get them too.
Flickable {
    id: root
    property var app: null
    readonly property ThemeSet theme: Phone.theme
    clip: true; boundsBehavior: Flickable.StopAtBounds
    contentHeight: column.height + (root.app ? root.app.covered : 0)
    Column {
        id: column
        x: root.theme.px(22); width: root.width - 2 * x
        topPadding: root.theme.px(44)
        Heading { x: 0; text: "Sharing"; bottomPadding: root.theme.px(12) }
        SetGroup {
            title: "From"
            SetRow {
                tappable: false
                label: WatchService.name || "Your watch"
                detail: !WatchService.available ? "The watch service isn't running" : !WatchService.paired ? "No watch is joined. Settings, Devices joins one"
                      : !WatchService.connected ? "Not in reach" : "Connected" + (WatchService.battery < 0 ? "" : ", " + WatchService.battery + "%")
            }
        }
        SetGroup { title: "To"; WatchComputers { width: parent.width } }
        SetNote { text: "Readings go straight from this phone to a computer you turn on, and nowhere else." }
    }
}
