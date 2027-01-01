import QtQuick
import "../../"

// Holds one row of a list and folds it away once it is `gone`.
Item {
    id: root
    property bool gone: false
    property real gap: 0
    signal folded()
    readonly property SpringFollower _there: SpringFollower { role: "page"; target: root.gone ? 0 : 1; epsilon: 0.004; onValueChanged: root._look() }
    readonly property real there: Math.max(0, Math.min(1, root._there.value))
    height: root.there * (root.childrenRect.height + root.gap)
    opacity: root.gone ? root.there * root.there : 1
    enabled: !root.gone
    clip: root.there < 1
    onGoneChanged: root._look()
    function _look() { if (root.gone && root._there.value <= 0.004) Qt.callLater(root.folded) }
}
