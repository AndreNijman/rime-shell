import QtQuick
import Quickshell
import Quickshell.Wayland
import "../"
import "../components"
import "../components/controls"
import "state"

// The window the new bar's panels open in, one per output. Built the first time
// one opens there; closed it is one pixel, draws nothing and wakes nobody
// (SurfaceLifecycle's kept window).
PanelWindow {
    id: root
    required property var bar             // BarWindow
    screen: root.bar.screen
    objectName: "barPanels"

    readonly property bool here: BarState.screen === root.bar.screenName
    readonly property bool open: root.here && BarState.key !== ""
    // One that takes no keyboard (`keys: false`) leaves it to the app under it,
    // and takes no click beside itself.
    readonly property bool quiet: root.open && BarState.panels[BarState.key].keys === false
    readonly property bool grabbing: root.open && !root.quiet || root.here && BarState.aiming
    readonly property bool closing: root.alive && !root.open
    readonly property var  slots: [card, sheet, left, right, point]
    readonly property bool alive: right.alive || left.alive || card.alive || sheet.alive || point.alive

    anchors.top:    true
    anchors.bottom: !life.parked
    anchors.left:   !life.parked
    anchors.right:  !life.parked
    implicitWidth: 1; implicitHeight: 1
    exclusionMode: ExclusionMode.Ignore
    color: "transparent"
    visible: life.windowVisible
    updatesEnabled: life.windowUpdates

    WlrLayershell.layer: WlrLayer.Overlay
    // Kept until the close has ended while something else opens: let go at once,
    // a window could be given the keys first, and that closes what is opening.
    WlrLayershell.keyboardFocus: (root.grabbing || root.closing && Popups.anyOpen) && !life.parked ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None

    SurfaceLifecycle {
        id: life
        name: "bar-panels"
        // The bodies carry the movement (BarBody); this keeps the window.
        open: root.open || root.alive || BarState.aiming
        enterDuration: 0; exitDuration: 0
        surface: stage
        keepWindow: true
        parkable: ShellState.activeFullscreenToplevel === null
    }

    // With the keyboard it must also take the click beside it (QuickControl).
    mask: Region { item: life.parked ? null : root.grabbing ? outside : root.quiet ? (root.slots.find(s => s.alive) || right).hold : null }

    Item {
        id: stage
        anchors.fill: parent
        focus: true
        Keys.onEscapePressed: Popups.closeAll()
        Keys.onPressed: function (event) { InputModality.key(event); event.accepted = false }

        Shortcut {
            sequence: "Escape"
            enabled: root.grabbing
            onActivated: Popups.closeAll()
        }
        Shortcut {
            sequence: "Meta+Q"
            enabled: root.grabbing
            onActivated: Popups.closeAll()
        }

        // Under a card the rest stands back.
        Rectangle {
            anchors.fill: parent
            color: Theme.fixedBlack
            opacity: card.body.open ? 0.47 : 0
            visible: opacity > 0
            Behavior on opacity { MotionFade {} }
        }

        MouseArea {
            id: outside
            anchors.fill: parent
            enabled: root.grabbing
            acceptedButtons: Qt.AllButtons
            onClicked: Popups.closeAll()
            // Where the pointer is, for a panel that opens there.
            hoverEnabled: BarState.aiming
            onEntered: BarState.aim(root.bar.screenName, mouseX, mouseY)
            onPositionChanged: e => BarState.aim(root.bar.screenName, e.x, e.y)
        }
        // Not just now: the panel has changed under the pointer (BarPanel.steady).
        MouseArea {
            anchors.fill: parent
            enabled: root.grabbing && root.slots.some(s => s.panel !== null && s.panel.shown && s.panel.steady)
            acceptedButtons: Qt.AllButtons
        }
        // A click on one of the bar's icons is that icon's.
        MouseArea {
            width: parent.width; height: root.bar.barHeight
            enabled: root.grabbing && !BarState.aiming
            onClicked: e => { if (!root.bar.press(e.x, e.y)) Popups.closeAll() }
        }

        BarSlot { id: sheet; kind: "sheet"; bar: root.bar; here: root.here; ready: !life.parked && life.windowSized }
        BarSlot { id: card;  kind: "card";  bar: root.bar; here: root.here; ready: !life.parked && life.windowSized }
        BarSlot { id: left;  kind: "left";  bar: root.bar; here: root.here; ready: !life.parked && life.windowSized }
        BarSlot { id: right; kind: "right"; bar: root.bar; here: root.here; ready: !life.parked && life.windowSized }
        BarSlot { id: point; kind: "point"; bar: root.bar; here: root.here; ready: !life.parked && life.windowSized }
    }
}
