import QtQuick
import Quickshell
import "../"

// ============================================================
// BarTooltip — hover label for an item in the bar.
//
// Drawn in its own popup surface below the bar, not as a Controls
// ToolTip. A ToolTip is a Popup inside the bar window, which is only
// as tall as the bar, so Qt pushed the label back down over the item
// it described. A Popup takes every press inside its bounds, so once
// the label appeared, clicks on that item hit the label and the item
// never got its right-click. This surface has an empty input mask and
// sits outside the bar, so it cannot take a click from anything.
//
//     BarTooltip { target: someMouseArea; text: "…"; shown: someMouseArea.containsMouse }
// ============================================================

PopupWindow {
    id: tip
    // Sized for the output the bar item is on. A PopupWindow's own `screen` is
    // not the output it is anchored to (measured: tests/check-scale-tokens.sh), so the
    // factor comes from the anchor's window.
    readonly property ThemeSet theme: ThemeSet {
        scale: Theme.factorForScreen(tip.anchor.window ? tip.anchor.window.screen : null)
    }

    required property Item target
    property string text: ""
    property bool shown: false
    property int delay: 500
    // Which side of the target it opens on: below for the bar, to the left for
    // a column of icon tabs at a panel's right edge, where below would cover
    // the next tab.
    property bool leftOf: false

    property bool _armed: false

    anchor.item: target
    anchor.edges: tip.leftOf ? Edges.Left : Edges.Bottom
    anchor.gravity: tip.leftOf ? Edges.Left : Edges.Bottom
    anchor.margins.top: tip.leftOf ? 0 : 6
    anchor.margins.left: tip.leftOf ? -6 : 0
    // Kept clear of the screen's edge: centred under the bell, the last icon,
    // the label ran under the frame's corner at the right edge, and labwc does
    // not slide a layer surface's popup back (measured; the positioner's
    // SlideX changed nothing). So the anchor rectangle moves by the overhang,
    // worked out once as the label arms.
    property real _shift: 0
    function _place() {
        const w = tip.anchor.window
        if (tip.leftOf || !w || !tip.target) { tip._shift = 0; return }
        const c = tip.target.mapToItem(null, tip.target.width / 2, 0).x
        const half = tip.implicitWidth / 2
        // Clear of the screen frame and its rounded inner corner, which
        // are drawn above it.
        const room = tip.theme.borderWidth + tip.theme.cornerRadius
        tip._shift = c + half > w.width - room ? (w.width - room) - (c + half)
                   : c - half < room           ? room - (c - half)
                   : 0
    }
    anchor.rect.x: tip._shift
    anchor.rect.y: 0
    anchor.rect.width: tip.target ? tip.target.width : 0
    anchor.rect.height: tip.target ? tip.target.height : 0

    color: "transparent"
    mask: Region {}   // no input region → never blocks clicks

    implicitWidth: label.implicitWidth + 16
    implicitHeight: label.implicitHeight + 10
    visible: _armed && shown && text !== ""

    onShownChanged: {
        if (shown) armTimer.restart()
        else { armTimer.stop(); _armed = false }
    }
    // Built already shown (a LazyLoader that makes it on hover): no change
    // signal comes, so arm here.
    Component.onCompleted: if (shown) armTimer.restart()

    Timer {
        id: armTimer
        interval: tip.delay
        onTriggered: { tip._place(); tip._armed = true }
    }

    // It settles into place as it appears: 96 % → 100 % from its top edge,
    // toward the bar item, on the spring curve (the compositor fades the popup
    // itself in). A scale, not a slide: the surface is exactly the label's
    // size, so any travel would be clipped at its edge.
    property real _drop: 0
    onVisibleChanged: if (visible) { tip._drop = 1; dropAnim.restart() }
    NumberAnimation {
        id: dropAnim
        target: tip; property: "_drop"; to: 0
        duration: Motion.surfaceEnterSmall
        easing.type: Easing.BezierSpline; easing.bezierCurve: Motion.springCurve
    }

    Rectangle {
        anchors.fill: parent
        // The new top bars' look: rounder, with their panels' faint rim.
        radius: SettingsService.newBar ? tip.theme.px(9) : 6
        color: Theme.background
        border.color: SettingsService.newBar ? Theme.surfaceSelected : Theme.border
        border.width: 1
        transformOrigin: tip.leftOf ? Item.Right : Item.Top
        scale: Motion.reduced ? 1 : 1 - 0.04 * tip._drop

        Text {
            id: label
            anchors.centerIn: parent
            text: tip.text
            color: Theme.text
            font.pixelSize: tip.theme.fs(12)
        }
    }
}
