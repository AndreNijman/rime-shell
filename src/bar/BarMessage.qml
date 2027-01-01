import QtQuick
import Quickshell
import Quickshell.Services.Notifications
import QtQuick.Shapes
import Quickshell.Wayland
import "../"
import "../components"
import "../components/controls"
import "../popups"
import "../services"
import "state"

// A notification, out of the clock's plates: they fuse, grow into its card and
// part again when it goes. Which one is up, and for how long, is ToastQueue's,
// as in the classic bar. It takes no keyboard: it comes unasked.
PanelWindow {
    id: root
    required property var bar             // BarWindow
    screen: root.bar.screen
    objectName: "barMessage"
    readonly property ThemeSet theme: root.bar.theme
    readonly property real k: root.theme.scale
    readonly property alias toast: toast
    readonly property alias body: body

    anchors.top:   true
    anchors.left:  !life.parked
    anchors.right: !life.parked
    implicitWidth: 1
    // Room for the swell of a fast edge.
    implicitHeight: life.parked ? 1 : Math.ceil(body.rest.y + card.height + 44 * root.k)
    exclusionMode: ExclusionMode.Ignore
    color: "transparent"
    visible: life.windowVisible
    updatesEnabled: life.windowUpdates
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.keyboardFocus: WlrKeyboardFocus.None
    mask: Region { item: body.open && !life.parked ? black : null }

    SurfaceLifecycle {
        id: life
        name: "bar-message"
        open: toast.showing || body.alive
        enterDuration: 0; exitDuration: 0
        surface: stage
        keepWindow: true
        parkable: ShellState.activeFullscreenToplevel === null
    }

    ToastQueue {
        id: toast
        surfaceIdle: !body.alive
        // Not over the notification centre, a sheet or a card, nor on a panel
        // that reaches as far as the middle.
        blocked: {
            if (Popups.notificationsOpen) return true
            const p = BarState.key !== "" && BarState.screen === root.bar.screenName ? BarState.panels[BarState.key] : null
            if (!p) return false
            if (p.kind === "sheet" || p.kind === "card") return true
            const slot = root.bar.panels ? root.bar.panels.slots.find(s => s.kind === p.kind) : null
            return !!slot && slot.body.rest.l < body.rest.r && slot.body.rest.r > body.rest.l
        }
        Component.onCompleted: toast.applyOpenState()
        Component.onDestruction: Popups.notificationToastOpen = false
    }
    Binding {
        target: Popups; property: "barMessage"
        when: toast.showing
        value: body.rest.y + body.rest.h
        restoreMode: Binding.RestoreValue
    }

    BarBody {
        id: body
        kind: "sheet"
        edge: root.bar.style.y === 0
        k: root.k
        outW: root.bar.width
        outH: root.bar.screen ? root.bar.screen.height : 1
        // With no bar on the screen (fullscreen, focus mode) or no plate (Thaw)
        // it comes out of the edge itself.
        readonly property bool bare: !root.bar.visible || !root.bar.shown
        plate: body.bare ? { l: outW / 2 - 60 * k, r: outW / 2 + 60 * k, y: root.bar.plate.y, h: 0 }
             : root.bar.style.solid ? root.bar.plate : Object.assign({}, root.bar.plate, { h: 0 })
        style: root.bar.style
        group: body.bare ? null : root.bar.group
        w: Math.min(440 * root.k, outW - 24 * root.k)
        h: card.height
        ready: life._ready
        open: toast.showing
    }

    Item {
        id: stage
        anchors.fill: parent

        Shape {
            id: shape
            anchors.fill: parent
            visible: body.path !== ""
            preferredRendererType: Shape.CurveRenderer
            ShapePath {
                fillColor: Theme.background
                strokeWidth: -1
                PathSvg { path: body.path }
            }
        }
        MouseArea {
            id: black
            x: body.rest.l; y: 0
            width: body.rest.r - body.rest.l; height: body.rest.y + body.rest.h
            acceptedButtons: Qt.AllButtons
        }

        BarCut {
            id: cut
            readonly property real over: Math.max(1, Math.min(40 * root.k, (body.rest.h - root.bar.style.h * root.k) / 2))
            by: shape
            cut: body.alive && (body.moving || !life._ready)
            visible: body.alive
            // As wide as the plates or the card, whichever is wider.
            width: Math.ceil(Math.max(body.w, root.bar.group.x3 - root.bar.group.x0))
            height: Math.ceil(body.rest.y + Math.max(card.height, root.bar.barHeight))
            x: Math.floor((body.outW - width) / 2)

            BarPlates {
                x: -cut.x
                width: body.outW
                screenName: root.bar.screenName
                of: root.bar.middle
                enabled: false
                ink: Theme.textPrimary
                // Gone by the time the black is 40 px deeper, half way for a short
                // message, and back as it returns.
                opacity: body.bare ? 0 : Math.max(0, Math.min(1, 1 - (body.frame.h - root.bar.style.h * root.k) / cut.over))
                visible: opacity > 0
            }

            Item {
                id: card
                x: body.rest.x - cut.x; y: body.rest.y
                width: body.w
                height: Math.max(70 * root.k, row.height + 32 * root.k)
                readonly property var n: toast.current
                property real there: body.open ? 1 : 0
                Behavior on there { MotionFade { role: "fadeOut" } }
                // It comes once the plates' contents have gone.
                readonly property real from: Math.max(0.45 * body.rest.h, root.bar.style.h * root.k + cut.over)
                opacity: card.there * Math.max(0, Math.min(1, (body.frame.h - card.from) / Math.max(1, 0.92 * body.rest.h - card.from)))
                Accessible.role: Accessible.AlertMessage
                Accessible.name: card.n ? [card.n.appName, card.n.summary, card.n.body].filter(t => t).join(". ") : ""

                Rectangle {
                    id: tile
                    anchors { left: parent.left; leftMargin: 20 * root.k; top: parent.top; topMargin: 16 * root.k }
                    width: 36 * root.k; height: width; radius: 11 * root.k
                    color: Theme.surfaceHigh
                    Image {
                        id: icon
                        anchors.centerIn: parent
                        width: 20 * root.k; height: width
                        sourceSize: Qt.size(width * 2, width * 2)
                        source: card.n ? IconService.forNotification(card.n.appIcon, card.n.desktopEntry, card.n.appName) : ""
                        fillMode: Image.PreserveAspectFit
                        visible: status === Image.Ready
                    }
                    BarIcon {
                        anchors.centerIn: parent
                        visible: !icon.visible
                        size: 19 * root.k
                        name: "bell"
                        color: Theme.textSecondary
                    }
                    // Critical is told by more than a colour: the name says it too.
                    Rectangle {
                        visible: !!card.n && card.n.urgency === NotificationUrgency.Critical
                        anchors.fill: parent; radius: parent.radius
                        color: "transparent"
                        border { width: 1.5 * root.k; color: Theme.danger }
                    }
                }
                Column {
                    id: row
                    anchors { left: tile.right; leftMargin: 14 * root.k; right: parent.right; rightMargin: 20 * root.k; top: tile.top }
                    spacing: 3 * root.k
                    Item {
                        width: parent.width; height: title.height
                        BarText {
                            id: title
                            k: root.k
                            width: parent.width - app.width - close.width - 12 * root.k
                            text: card.n ? card.n.summary || card.n.appName || "" : ""
                            textFormat: Text.PlainText
                            font.pixelSize: root.theme.fs(14); font.weight: Font.DemiBold
                            color: Theme.textPrimary
                            wrapMode: Text.WordWrap; maximumLineCount: 2; elide: Text.ElideRight
                        }
                        BarText {
                            id: app
                            k: root.k
                            anchors { right: close.left; rightMargin: 2 * root.k; baseline: title.baseline }
                            width: Math.min(implicitWidth, 110 * root.k)
                            text: (card.n && card.n.urgency === NotificationUrgency.Critical ? "Urgent" : card.n && card.n.summary ? card.n.appName : "") || ""
                            textFormat: Text.PlainText
                            font.pixelSize: root.theme.fs(12)
                            color: card.n && card.n.urgency === NotificationUrgency.Critical ? Theme.danger : Theme.textSecondary
                            elide: Text.ElideRight
                        }
                        BarGlyphButton {
                            id: close
                            anchors { right: parent.right; rightMargin: -8 * root.k; verticalCenter: app.verticalCenter }
                            icon: "close"; iconSize: 13 * root.k
                            label: "Close"
                            focusOnPress: false
                            onActivated: toast.startDismiss()
                        }
                    }
                    BarText {
                        k: root.k
                        width: parent.width
                        visible: text !== ""
                        text: card.n ? card.n.body : ""
                        textFormat: Text.StyledText
                        color: Theme.textPrimary; opacity: 0.84
                        wrapMode: Text.WordWrap; maximumLineCount: 2; elide: Text.ElideRight
                    }
                    Flow {
                        width: parent.width
                        spacing: 8 * root.k
                        topPadding: 6 * root.k
                        visible: !!card.n && (card.n.hasInlineReply || card.n.actions.length > 0)
                        Press {
                            visible: !!card.n && card.n.hasInlineReply
                            text: card.n && card.n.inlineReplyPlaceholder || "Reply"
                            onActivated: toast.reply()
                        }
                        Repeater {
                            model: card.n ? card.n.actions : []
                            Press {
                                required property var modelData
                                text: modelData ? modelData.text : ""
                                onActivated: { modelData.invoke(); toast.startDismiss() }
                            }
                        }
                    }
                }
            }
        }
    }

    component Press: RimePressable {
        id: press
        property string text: ""
        width: Math.min(name.implicitWidth + 28 * root.k, 200 * root.k); height: 32 * root.k
        radius: 10 * root.k
        pressedScale: Motion.reduced ? 1 : 0.96
        focusOnPress: false
        Accessible.name: press.text
        Rectangle {
            anchors.fill: parent; radius: press.radius
            color: press.hovered || press.pressed ? Theme.surfaceSelected : Theme.surfaceHigh
            Behavior on color { MotionColor {} }
        }
        BarText {
            id: name
            k: root.k
            anchors { fill: parent; leftMargin: 14 * root.k; rightMargin: 14 * root.k }
            horizontalAlignment: Text.AlignHCenter
            text: press.text
            textFormat: Text.PlainText
            font.weight: Font.DemiBold
            color: Theme.textPrimary
            elide: Text.ElideRight
        }
    }
}
