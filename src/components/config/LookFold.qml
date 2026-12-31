import QtQuick
import "../../"

// Its content opens and closes by height. A plain holder in the classic look,
// where it shows and hides at once, as those rows always have.
Item {
    id: root
    property bool open: true
    default property alias content: col.data
    property alias spacing: col.spacing

    property bool _ready: false
    Component.onCompleted: root._ready = true

    // How far open it is. A distance, so Reduce motion makes it a step.
    property real amount: root.open ? 1 : 0
    Behavior on amount {
        enabled: root._ready && SettingsLook.on && SettingsLook.settled && root.Window.window !== null && Motion.spatial(1000) > 0
        NumberAnimation {
            duration: root.open ? SettingsLook.foldOpen : SettingsLook.foldClose
            easing.type: Easing.BezierSpline
            easing.bezierCurve: root.open ? SettingsLook.glide : Motion.standard
        }
    }

    // Open without the movement: a search that lands inside needs the rows in
    // their places now.
    function openNow() { root._ready = false; root.open = true; root._ready = true }

    width: parent ? parent.width : 0
    implicitHeight: Math.round(col.implicitHeight * root.amount)
    height: implicitHeight
    visible: root.open || root.amount > 0
    enabled: root.open
    clip: root.amount < 1

    Column {
        id: col
        width: parent.width
        opacity: Math.min(1, root.amount * 1.3)
    }
}
