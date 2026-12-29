import QtQuick

// Pages side by side, one to a swipe: months, weeks or days. `at` is the one in front, counted from `from`.
ListView {
    id: root
    property int from: 0
    property int to: 0
    property int at: 0
    signal swiped(int at)               // by a finger, not by `at`

    orientation: ListView.Horizontal
    snapMode: ListView.SnapOneItem
    highlightRangeMode: ListView.StrictlyEnforceRange
    preferredHighlightBegin: 0; preferredHighlightEnd: 0
    highlightMoveDuration: 0
    boundsBehavior: Flickable.StopAtBounds
    flickDeceleration: 6000
    maximumFlickVelocity: 6000
    cacheBuffer: Math.max(0, width)     // the one on either side
    reuseItems: true
    model: root.to - root.from + 1
    currentIndex: 0

    property bool _set: false
    function _go() {
        if (root.width <= 0 || root.moving) return
        root._set = true
        root.currentIndex = root.at - root.from
        root.positionViewAtIndex(root.currentIndex, ListView.SnapPosition)
        root._set = false
    }
    Component.onCompleted: root._go()
    onWidthChanged: root._go()
    onAtChanged: if (root.currentIndex !== root.at - root.from) root._go()
    onCurrentIndexChanged: if (!root._set && root.moving) root.swiped(root.from + root.currentIndex)
}
