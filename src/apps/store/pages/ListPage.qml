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
    fixed: true
    subtitle: root.count > 0 ? root.count + (root.count === 1 ? " app" : " apps") : ""
    Component.onCompleted: Store.ask("list", { source: root.source, category: root.category }, (ok, m, e) => { root.asked = true; if (ok) root.apps = e.apps; else root.say(m, true) })

    middle: ListView {
        id: list
        anchors { fill: parent; leftMargin: Phone.edge; rightMargin: Phone.edge }
        clip: true
        boundsBehavior: Flickable.StopAtBounds
        model: root.apps
        delegate: AppRow { required property var modelData; width: list.width; app: modelData; onTapped: root.app.go("AppInfoPage", { card: modelData }) }
        footer: Line {
            width: list.width; horizontalAlignment: Text.AlignHCenter; quiet: true; size: 14; padding: root.theme.px(16)
            text: root.asked && root.apps.length < root.count ? "The first " + root.apps.length + " are here. Search finds the rest." : ""
        }
    }
}
