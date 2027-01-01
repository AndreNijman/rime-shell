import QtQuick
import Quickshell.Services.Notifications
import "../"
import "../../"
import "../../services"
import "../../services/notifications/notiftime.js" as Ago
import "../../components/controls"

// One notification in the panel. It keeps its own copy of what it says, since
// the notification is gone by the time the card has left.
Item {
    id: root
    readonly property ThemeSet theme: ThemeSet { scale: Theme.factorForSize(Screen.width, Screen.height) }
    required property var modelData
    required property int index
    property var owner: null             // NotificationsPanel
    signal reveal()

    readonly property int id_: root.modelData.id
    property QtObject note: root.modelData.note
    readonly property bool live: !!root.note
    property var said: ({ app: "", title: "", body: "", icon: "", entry: "", actions: [], urgent: false, reply: false, replyLabel: "", at: 0 })
    function _read() {
        const n = root.note
        if (!n) return
        root.said = { app: n.appName || "", title: n.summary || "", body: n.body || "", icon: n.appIcon || "", entry: n.desktopEntry || "",
                      actions: [...(n.actions || [])], urgent: n.urgency === NotificationUrgency.Critical,
                      reply: n.hasInlineReply || false, replyLabel: n.inlineReplyPlaceholder || "Reply", at: NotificationService.arrivedAt(n) || root.said.at }
    }
    // Said anew under the same id, it arrived anew.
    function _again() { root._read(); root.said = Object.assign({}, root.said, { at: Date.now() }); if (root.owner) root.owner.now = Date.now() }
    onNoteChanged: root._read()
    Component.onCompleted: root._read()
    Connections {
        target: root.note
        ignoreUnknownSignals: true
        function onSummaryChanged() { root._again() }
        function onBodyChanged() { root._again() }
        function onAppIconChanged() { root._read() }
        function onActionsChanged() { root._read() }
        function onHasInlineReplyChanged() { root._read() }
        function onInlineReplyPlaceholderChanged() { root._read() }
    }

    // Its place in a Clear all: the lowest goes first.
    property int rank: 0
    Connections {
        target: root.owner
        function onClearing(order) { const i = order.indexOf(root.id_); root.rank = i < 0 ? 0 : order.length - 1 - i }
    }

    readonly property bool replying: root.live && root.said.reply && root.owner !== null && root.owner.replyId === root.id_
    onReplyingChanged: {
        field.forget()
        if (root.replying) Qt.callLater(() => { if (root.replying) { root.reveal(); field.focusIt() } })
    }
    // Everything that reads the notification comes before the last line: it is
    // destroyed by it.
    function send() {
        const text = field.text, n = root.note
        if (!root.replying || text.trim() === "" || !n) return
        root.owner._after(root.id_)
        root.owner.replyId = null
        n.sendInlineReply(text)
    }
    function primary() { for (const a of root.said.actions) if (a && a.identifier === "default") { a.invoke(); return } }
    function focusIt() { main.forceActiveFocus(Qt.OtherFocusReason) }

    readonly property real _pad: root.theme.px(14)
    readonly property real _left: root.theme.px(44)
    // Added up from the texts themselves: a column knows its height one step
    // after the list has laid the card out.
    readonly property real _top: Math.max(root.theme.px(18), title.implicitHeight) + (body.text !== "" ? body.implicitHeight + root.theme.px(2) : 0)
    // What a press on the card does needs no button when the app gave it no word.
    readonly property var  _offered: root.said.actions.filter(a => a && (a.identifier !== "default" || a.text))
    readonly property bool _buttons: root.said.reply || root._offered.length > 0
    height: 2 * root._pad + root._top + (root._buttons ? buttons.implicitHeight + root.theme.px(9) : 0) + (root.replying ? field.height + root.theme.px(8) : 0)

    // ── Pushed to the side ───────────────────────────────────────────────────
    // It follows the pointer; let go past two fifths of its width, or fast, it
    // goes on and is put away, otherwise it settles back.
    property real pushed: 0
    DragHandler {
        target: null
        yAxis.enabled: false
        enabled: !root.replying
        onActiveTranslationChanged: if (active) { back.stop(); root.pushed = activeTranslation.x }
        onActiveChanged: if (!active) root._let(centroid.velocity.x)
    }
    function _let(speed) {
        if (Math.abs(root.pushed) > 0.4 * root.width || Math.abs(speed) > 600) {
            away.to = (root.pushed !== 0 ? Math.sign(root.pushed) : Math.sign(speed)) * (root.width + root.theme.px(24))
            away.duration = Motion.travel(1) > 0 ? Math.round(1000 * Math.abs(away.to - root.pushed) / Math.max(Math.abs(speed), 900)) : 0
            away.start()
        } else back.start()
    }
    NumberAnimation { id: back; target: root; property: "pushed"; to: 0; duration: Motion.settle; easing.type: Easing.BezierSpline; easing.bezierCurve: Motion.standardDecel }
    NumberAnimation { id: away; target: root; property: "pushed"; onFinished: if (root.owner) root.owner.dismiss(root.id_) }

    Keys.onPressed: function (event) {
        if (field.input.activeFocus) return
        const plain = !(event.modifiers & (Qt.ControlModifier | Qt.AltModifier | Qt.MetaModifier))
        if (event.key === Qt.Key_Delete || event.key === Qt.Key_Backspace) root.owner.dismiss(root.id_)
        else if (event.key === Qt.Key_R && plain && root.said.reply) root.owner.openReply(root.id_)
        else return
        event.accepted = true
    }

    BarPart {
        id: card
        width: parent.width; height: parent.height
        Item {
            anchors.fill: parent
            transform: Translate { x: root.pushed }
            opacity: 1 - 0.5 * Math.min(1, Math.abs(root.pushed) / Math.max(1, root.width))
            Rectangle {
                anchors.fill: parent; radius: Math.max(0, root.theme.cornerRadius - root.theme.px(3))
                readonly property color base: root.said.urgent ? Qt.tint(Theme.surfaceRaised, Qt.alpha(Theme.danger, 0.14)) : Theme.surfaceRaised
                color: over.hovered ? Qt.tint(base, Qt.alpha(Theme.textPrimary, 0.04)) : base
                Behavior on color { MotionColor { role: "hover" } }
            }
            HoverHandler { id: over }
            // The card itself: Return does what the app asked a press to do.
            RimePressable {
                id: main
                objectName: "note:" + root.said.title
                anchors.fill: parent
                radius: root.theme.px(14)
                pressedScale: 1
                Accessible.role: Accessible.ListItem
                Accessible.name: (root.said.app !== "" ? root.said.app + ": " : "") + root.said.title
                Accessible.description: root.said.body
                onActiveFocusChanged: if (activeFocus) root.reveal()
                onActivated: root.primary()
                RimeFocusRing { target: main }
            }
            Image {
                id: face
                x: root._pad; y: root._pad
                width: root.theme.px(20); height: width
                source: IconService.forNotification(root.said.icon, root.said.entry, root.said.app)
                sourceSize: Qt.size(Math.ceil(width * Screen.devicePixelRatio), Math.ceil(height * Screen.devicePixelRatio))
                fillMode: Image.PreserveAspectFit
                visible: status === Image.Ready
            }
            BarIcon { visible: !face.visible; x: root._pad; y: root._pad; size: root.theme.px(18); name: root.said.reply ? "chat" : "bell"; color: Theme.textSecondary }
            BarText {
                id: title
                x: root._left; y: root._pad
                width: age.x - x - root.theme.px(8)
                k: root.theme.scale; text: root.said.title; textFormat: Text.PlainText
                font.weight: Font.DemiBold; color: Theme.textPrimary
                wrapMode: Text.Wrap; maximumLineCount: 2; elide: Text.ElideRight
            }
            BarText {
                id: age
                anchors { right: cross.left; rightMargin: root.theme.px(2); verticalCenter: cross.verticalCenter }
                width: Math.min(implicitWidth, root.theme.px(140))
                k: root.theme.scale; textFormat: Text.PlainText
                text: [root.said.app !== root.said.title ? root.said.app : "", Ago.ago(root.said.at, root.owner ? root.owner.now : 0, Time.use24h)].filter(s => s !== "").join(", ")
                font.pixelSize: root.theme.fs(12); font.weight: Font.Normal; color: Theme.textSecondary; elide: Text.ElideMiddle
            }
            BarGlyphButton {
                id: cross
                anchors { right: parent.right; rightMargin: root.theme.px(7) }
                y: root.theme.px(7)
                icon: "close"; iconSize: root.theme.px(15); label: "Dismiss " + root.said.title
                onActiveFocusChanged: if (activeFocus) root.reveal()
                onActivated: root.owner.dismiss(root.id_)
            }
            BarText {
                id: body
                x: root._left; y: root._pad + Math.max(root.theme.px(18), title.implicitHeight) + root.theme.px(2)
                width: parent.width - x - root._pad
                k: root.theme.scale; text: root.said.body; textFormat: Text.StyledText
                font.pixelSize: root.theme.fs(12); font.weight: Font.Normal; color: Theme.textSecondary; linkColor: Theme.accentText
                wrapMode: Text.Wrap; maximumLineCount: 3; elide: Text.ElideRight
                visible: text !== ""
            }
            // Placed by hand: a Flow wraps one step late, and the list would
            // already have made room for the row too many.
            Item {
                id: buttons
                visible: root._buttons
                x: root._left; y: root._pad + root._top + root.theme.px(9)
                width: parent.width - x - root._pad
                readonly property real between: root.theme.px(6)
                readonly property var spots: {
                    const out = []
                    let x = 0, y = 0
                    for (let i = 0; i < each.count; i++) {
                        const it = each.itemAt(i)
                        if (!it) continue
                        if (x > 0 && x + it.implicitWidth > buttons.width) { x = 0; y += it.implicitHeight + buttons.between }
                        out.push({ x: x, y: y, end: y + it.implicitHeight })
                        x += it.implicitWidth + buttons.between
                    }
                    return out
                }
                implicitHeight: buttons.spots.length > 0 ? buttons.spots[buttons.spots.length - 1].end : 0
                height: implicitHeight
                Repeater {
                    id: each
                    // null is the answer, the rest are the app's own.
                    model: (root.said.reply ? [null] : []).concat(root._offered)
                    PanelButton {
                        required property var modelData
                        required property int index
                        readonly property var spot: buttons.spots[index] || ({ x: 0, y: 0 })
                        readonly property bool answers: root.said.reply && index === 0
                        x: spot.x; y: spot.y
                        text: answers ? root.said.replyLabel : modelData ? modelData.text || "Open" : ""
                        label: text + ": " + root.said.title
                        onActiveFocusChanged: if (activeFocus) root.reveal()
                        onActivated: if (answers) root.owner.openReply(root.id_); else if (modelData) modelData.invoke()
                    }
                }
            }
            Row {
                visible: root.replying
                x: root._left; y: buttons.y + buttons.height + root.theme.px(8)
                width: parent.width - x - root._pad
                spacing: root.theme.px(8)
                Keys.onEscapePressed: { root.owner.replyId = null; root.focusIt() }
                PanelField { id: field; width: parent.width - sendIt.width - parent.spacing; label: "Reply"; hint: "Reply to " + root.said.title; onAccepted: root.send() }
                PanelButton { id: sendIt; anchors.verticalCenter: parent.verticalCenter; text: "Send"; label: "Send reply"; tone: "go"; focusOnPress: false; interactive: field.text.trim() !== ""; onActivated: root.send() }
            }
        }
    }
}
