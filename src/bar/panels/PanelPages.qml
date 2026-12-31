import QtQuick
import "../../"

// The pages under a panel's tabs. Each is built on its first visit and kept;
// only the one in front asks the system anything (PanelPage's `looking`).
Item {
    id: root
    required property var panel          // the BarPanel
    property var    pages: []            // [{key, file}], in the order of the tabs
    property string current: ""
    property real   room: 10000
    property int    _was: 0
    property int    _side: 1
    readonly property int _at: root.pages.findIndex(p => p.key === root.current)
    property Item page: null             // the one in front
    // A page still waiting for its first answer stands as tall as the last one:
    // the panel goes to its new height once, not down and up again.
    property real _last: 0
    height: !root.page ? 0 : root.page.waiting && root._last > 0 ? root._last : root.page.height

    Repeater {
        id: all
        model: root.pages
        Loader {
            id: one
            required property var modelData
            required property int index
            readonly property bool front: root._at === index
            property bool visited: false
            width: root.width
            active: one.visited
            source: one.visited ? modelData.file : ""
            function look() {
                if (!one.front) { if (one.item) one.item.current = false; return }
                root._last = root.panel.shown ? root.height : 0
                root._side = index >= root._was ? 1 : -1
                root._was = index
                one.visited = true
                if (one.item) { one.item.side = root._side; one.item.current = true; root.page = one.item }
            }
            onFrontChanged: one.look()
            Component.onCompleted: one.look()
            onLoaded: {
                item.key = one.modelData.key
                item.panel = root.panel
                item.room = Qt.binding(() => root.room)
                item.side = root._side
                item.current = one.front
                if (one.front) root.page = item
            }
            onStatusChanged: if (status === Loader.Error) console.warn("Rime bar: " + modelData.file + " did not load")
        }
    }
}
