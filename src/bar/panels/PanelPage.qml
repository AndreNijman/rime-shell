import QtQuick
import "../"
import "../../"

// One of the pages under a panel's tabs (PanelPages.qml): a column of parts.
// Opening the panel brings them in with the rest; going from page to page only
// the new page's parts arrive, from the side of its tab, and the old one fades
// where it stands. To its parts it is the panel (`isBarPanel`, BarPart.qml).
Item {
    id: root
    readonly property ThemeSet theme: ThemeSet { scale: Theme.factorForSize(Screen.width, Screen.height) }
    default property alias content: column.data

    // Set by PanelPages.
    property var  panel: null            // the BarPanel
    property string key: ""             // which page it is, where two share a file
    property bool current: false
    property int  side: 1                // its tab is right (1) or left (-1) of the last one
    property real room: 10000            // how tall it may be
    readonly property bool shown: root.current && root.panel !== null && root.panel.shown
    // In front of somebody and done arriving: the time to ask the system.
    readonly property bool looking: root.shown && root.panel.clock >= 90

    property bool waiting: false         // nothing to show until the first answer is in

    readonly property bool isBarPanel: true
    readonly property real contentWidth: root.width
    readonly property real gap: root.theme.px(10)
    property real _own: 100
    readonly property real clock: root._own < 90 || root.panel === null ? root._own : root.panel.clock
    property var  entry: ({ ox: -1, dx: 0, dy: 0, wait: 0 })
    signal arriving()

    implicitHeight: column.implicitHeight
    height: implicitHeight
    enabled: root.current
    visible: opacity > 0
    opacity: 0

    Column { id: column; width: root.width; spacing: root.gap }

    function _with() {
        const e = root.panel.entry
        const at = root.mapToItem(root.panel, 0, 0)
        root.entry = { ox: e.ox < 0 ? -1 : e.ox - at.x / root.theme.scale, dx: e.dx, dy: e.dy, wait: e.wait + Math.max(0, at.y / root.theme.scale) * 0.00034 }
        root.arriving()
    }
    Connections { target: root.panel; function onArriving() { if (root.current) root._with() } }

    onCurrentChanged: root._turn()
    Component.onCompleted: root._turn()
    function _turn() {
        leave.stop()
        const moves = root.panel !== null && root.panel.shown
        if (!root.current) { if (moves) leave.start(); else root.opacity = 0; return }
        root.opacity = 1
        if (!moves) { root._own = 100; return }
        if (root.panel.clock < 90) { root._with(); return }
        root.entry = { ox: -1, dx: root.side * 26, dy: 0, wait: 0.02 }
        root._own = Motion.spring("plate").response > 0 ? 0 : 100
        root.arriving()
    }
    NumberAnimation { id: leave; target: root; property: "opacity"; to: 0; duration: Motion.fadeOut; easing.type: Easing.BezierSpline; easing.bezierCurve: Motion.standardDecel }
    FrameAnimation {
        running: root._own < 90
        onTriggered: {
            const c = root._own + Math.min(0.05, frameTime) / Math.max(0.05, Motion.spring("plate").response / 0.33)
            root._own = !root.shown || c > 0.9 ? 100 : c
        }
    }
}
