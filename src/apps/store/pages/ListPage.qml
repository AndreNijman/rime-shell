import QtQuick
import "../../kit"
import "../"
import "../../../"
import "../../../mobile"

// The apps of one kind: what fits a phone first, then what people use.
AppPage {
    id: root
    property var app: null
    property string category: ""
    property string source: "flathub"
    property int count: 0
    property var apps: []
    property bool asked: false
    list: apps_
    subtitle: root.count > 0 ? root.count + (root.count === 1 ? " app" : " apps") : ""
    Component.onCompleted: Store.ask("list", { source: root.source, category: root.category }, (ok, m, e) => { root.asked = true; if (ok) root.apps = e.apps; else root.say(m, true) })

    middle: AppList {
        id: apps_
        anchors.fill: parent; side: root.side
        model: root.apps
        onPicked: app => root.app.go("AppInfoPage", { card: app })
        header: PageTitle { page: root; x: root.side; width: apps_.width - 2 * x }
        footer: Note {
            x: root.side; width: apps_.width - 2 * x; topPadding: root.theme.px(14); bottomPadding: root.theme.px(18)
            text: root.asked && root.apps.length < root.count ? "The first " + root.apps.length + " are here. Search finds the rest." : ""
        }
    }
}
