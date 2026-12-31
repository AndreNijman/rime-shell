import QtQuick
import "../"

// One thing that is in the bar and in the dashboard: it travels between the
// two, and there is never a second one to be seen. The dashboard's black covers
// the bar's from the first frame to the last.
Item {
    id: root
    required property var    panel       // DashPanel
    required property Item   slot        // its place in the dashboard
    required property string from        // what it is in the bar (BarWindow.part)
    property bool            same: true  // the bar shows the same thing now

    property Item _there: null
    function _look() {
        const it = root.same && root.panel.bar ? root.panel.bar.part(root.from) : null
        root._there = it && it.visible && it.width > 0 ? it : null
    }
    Connections { target: root.panel; function onTripChanged() { root._look() } }
    onSameChanged: root._look()
    Component.onCompleted: root._look()

    readonly property real t: root._there ? root.panel.away : 1
    readonly property point _own: root.panel.within(root.parent)
    readonly property point _bar: root._there ? root.panel.overBar(root._there) : Qt.point(0, 0)
    readonly property point _here: root.panel.within(root.slot)
    x: root._bar.x + (root._here.x - root._bar.x) * root.t - root._own.x
    y: root._bar.y + (root._here.y - root._bar.y) * root.t - root._own.y
    width:  root._there ? root._there.width  + (root.slot.width  - root._there.width)  * root.t : root.slot.width
    height: root._there ? root._there.height + (root.slot.height - root._there.height) * root.t : root.slot.height
}
