import QtQuick
import Quickshell
import Quickshell.Services.Notifications
import "../"
import "../services"
import "lists.js" as Lists

// What one app has to say: the newest with its buttons, and opened, by its count
// or a hold, the older ones too. Tapped it does what the app meant by it, thrown
// sideways it is dismissed.
Item {
    id: root

    property var notes: []              // the newest first
    property string name: ""
    readonly property ThemeSet theme: Phone.theme
    property bool open: false
    property bool arriving: false       // in the notch: only what it says, on the notch's own colour
    property real room: Infinity        // how much of its height there is yet: a line waits for its own
    signal folded()
    signal gone()

    readonly property var n: root.notes[0] ?? null
    readonly property int many: root.notes.length
    readonly property bool summed: !root.open && root.many > 1
    // Two at the most beside Reply.
    readonly property bool replies: root.n !== null && root.n.hasInlineReply
    readonly property var writing: MobileNotes.replyTo !== null && root.notes.indexOf(MobileNotes.replyTo) >= 0 ? MobileNotes.replyTo : null
    readonly property var buttons: root.n ? root.n.actions.filter(a => a.identifier !== "default" && a.text !== "").slice(0, root.replies ? 2 : 3) : []
    readonly property int main: root.replies ? -1 : Lists.mainOf(root.buttons.map(b => b.text))
    readonly property int most: 4       // rows; the rest are a number
    readonly property bool hasMore: root.many > 1 || said.truncated || root.open

    readonly property var tones: root.arriving ? PhoneLook.dusk : PhoneLook.panel
    readonly property real above: root.theme.px(root.arriving ? 48 : 15)
    height: body.y + body.height + root.theme.px(root.arriving ? 18 : 15)
    Behavior on height { enabled: !root.arriving && MobileState.shade === 1; NumberAnimation { duration: Motion.notificationShift; easing.type: Easing.BezierSpline; easing.bezierCurve: Motion.emphasizedDecel } }

    function act(note) { MobileNotes.open(note); root.gone() }

    Accessible.role: Accessible.Button
    Accessible.name: root.n ? root.name + ", " + (root.many > 1 ? root.many + " notifications, " : "") + root.n.summary : ""
    Accessible.onPressAction: if (root.n) root.act(root.n)

    Rectangle {
        id: face
        width: parent.width; height: parent.height
        radius: root.theme.px(PhoneLook.corner.note)
        color: root.arriving ? "transparent" : PhoneLook.surface
        opacity: 1 - Math.min(1, Math.abs(x) / Math.max(1, width))
        border.width: !root.arriving && root.n && root.n.urgency === NotificationUrgency.Critical ? root.theme.px(2) : 0
        border.color: PhoneLook.ink

        MouseArea {
            anchors.fill: parent
            onClicked: if (root.n) root.act(root.n)
            pressAndHoldInterval: 450
            onPressAndHold: if (root.hasMore && !root.arriving) { Haptics.play("click"); root.folded() }
        }
        DragHandler {
            target: face
            enabled: root.writing === null
            yAxis.enabled: false
            property real speed: 0
            property bool told: false       // once a finger, however it wavers there
            onActiveTranslationChanged: {
                if (!active) return
                speed = centroid.velocity.x / Phone.width
                if (!told && Math.abs(face.x) > face.width * 0.35) { told = true; Haptics.play("tick") }
            }
            onActiveChanged: {
                if (active) { told = false; return }
                const out = Math.abs(face.x) > face.width * 0.35 || Math.abs(speed) > 1 && speed * face.x > 0
                slide.to = out ? (face.x > 0 ? 1 : -1) * face.width * 1.1 : 0
                slide.away = out
                slide.start()
            }
        }
        NumberAnimation {
            id: slide
            property bool away: false
            target: face; property: "x"; duration: Motion.notificationShift
            easing.type: Easing.BezierSpline; easing.bezierCurve: Motion.emphasizedDecel
            onFinished: if (away) { const all = root.notes.slice(); root.gone(); for (const n of all) n.dismiss() }
        }

        AppIcon {
            id: icon
            x: root.theme.px(root.arriving ? 26 : 15); y: root.above; width: root.theme.px(44); height: width
            ground: root.arriving ? PhoneLook.noticeHigh : PhoneLook.raised
            entry: root.n ? MobileNotes.entryFor(root.n) : null; fallback: root.name
            given: { IconService.revision
                     return root.n ? IconService.forNotification(root.n.appIcon, root.n.desktopEntry, root.n.appName) : "" }
        }
        Column {
            id: body
            anchors { left: icon.right; right: parent.right; leftMargin: root.theme.px(12); rightMargin: root.theme.px(root.arriving ? 28 : 16) }
            y: root.above
            height: Math.max(icon.height, implicitHeight)
            spacing: root.theme.px(2)
            Item {
                width: parent.width; height: title.implicitHeight
                Text {
                    id: title
                    width: parent.width - when.width - root.theme.px(10) - (count.visible ? count.width + root.theme.px(8) : 0); elide: Text.ElideRight
                    text: !root.n ? "" : root.summed ? Lists.sumUp(root.notes.map(n => n.summary)) : root.n.summary; color: root.tones.ink
                    textFormat: Text.PlainText
                    font.family: PhoneLook.font; font.pixelSize: root.theme.fs(PhoneLook.text.row); font.weight: Font.DemiBold
                }
                Rectangle {
                    id: count
                    visible: !root.arriving && root.hasMore
                    anchors { right: when.left; rightMargin: root.theme.px(8); verticalCenter: title.verticalCenter }
                    width: Math.max(root.theme.px(24), number.implicitWidth + root.theme.px(14)); height: root.theme.px(19); radius: height / 2
                    color: PhoneLook.raised
                    Text {
                        id: number
                        visible: root.many > 1
                        anchors.centerIn: parent
                        text: root.many; color: PhoneLook.ink
                        font.family: PhoneLook.font; font.pixelSize: root.theme.fs(PhoneLook.text.caption); font.weight: Font.DemiBold; font.features: { "tnum": 1 }
                    }
                    LineSign { visible: root.many === 1; anchors.centerIn: parent; width: root.theme.px(16); height: width; name: root.open ? "up" : "down"; ink: PhoneLook.ink }
                }
                Text {
                    id: when
                    anchors { right: parent.right; verticalCenter: title.verticalCenter }
                    text: root.n ? MobileNotes.timeOf(root.n) : ""; color: root.tones.second
                    font.family: PhoneLook.font; font.pixelSize: root.theme.fs(PhoneLook.text.label); font.features: { "tnum": 1 }
                }
            }
            Text {
                id: said
                visible: text !== ""
                opacity: body.y + y + height <= root.room ? 1 : 0
                Behavior on opacity { NumberAnimation { duration: Motion.fadeIn } }
                width: parent.width; elide: Text.ElideRight; wrapMode: Text.Wrap
                maximumLineCount: root.open ? 8 : 2
                text: !root.n ? "" : (root.summed && root.n.summary !== root.notes[1]?.summary ? root.n.summary + "  " : "") + MobileNotes.plain(root.n.body); color: root.tones.second
                textFormat: Text.PlainText
                font.family: PhoneLook.font; font.pixelSize: root.theme.fs(PhoneLook.text.small)
            }
            Loader {
                active: root.writing !== null && !root.arriving
                visible: active
                width: parent.width; height: active ? Phone.touch + root.theme.px(7) : 0
                sourceComponent: Item { ReplyField { y: root.theme.px(7); width: parent.width; note: root.writing } }
            }
            // A finger's height each, though they look less: they may stand close.
            Row {
                id: choices
                visible: !root.arriving && many > 0 && root.writing === null
                readonly property int many: root.buttons.length + (root.replies ? 1 : 0)
                spacing: root.theme.px(8)
                height: root.theme.px(50)
                readonly property real each: (body.width - spacing * (many - 1)) / Math.max(1, many)
                component Choice: TouchButton {
                    id: choice
                    property string says
                    property bool main: false
                    width: Math.min(choices.each, words.implicitWidth + root.theme.px(36)); height: choices.height
                    name: says
                    Rectangle {
                        y: parent.height - height; width: parent.width; height: root.theme.px(42); radius: height / 2; color: choice.main ? PhoneLook.lit : "transparent"
                        border.width: choice.main ? 0 : 1; border.color: PhoneLook.outline
                        Text { id: words; anchors.centerIn: parent; width: Math.min(implicitWidth, parent.width - root.theme.px(20)); elide: Text.ElideRight
                               text: choice.says; color: choice.main ? PhoneLook.litInk : PhoneLook.ink; textFormat: Text.PlainText
                               font.family: PhoneLook.font; font.pixelSize: root.theme.fs(PhoneLook.text.small); font.weight: Font.DemiBold }
                    }
                }
                Choice {
                    visible: root.replies
                    says: "Reply"; name: "Reply to " + (root.n ? root.n.summary : ""); main: true
                    onTapped: MobileNotes.replyTo = root.n
                }
                Repeater {
                    model: root.buttons
                    Choice {
                        required property var modelData
                        required property int index
                        says: modelData.text; main: index === root.main
                        // The card goes with its answer.
                        onTapped: { const a = modelData; root.gone(); MobileNotes.answer(a) }
                    }
                }
                Choice {
                    visible: SettingsService.navButtons
                    says: "Dismiss"; name: "Dismiss " + root.name
                    onTapped: { slide.to = face.width * 1.1; slide.away = true; slide.start() }
                }
            }
            Item { width: 1; height: root.theme.px(6); visible: root.open && root.many > 1 && choices.visible }
            // The older ones, a line each and a finger high.
            Repeater {
                model: root.open && !root.arriving ? root.notes.slice(1, root.most) : []
                Item {
                    id: older
                    required property var modelData
                    width: body.width; height: Phone.touch
                    Rectangle { width: parent.width; height: 1; color: PhoneLook.raised }
                    Text {
                        anchors { left: parent.left; right: parent.right; verticalCenter: parent.verticalCenter }
                        elide: Text.ElideRight; textFormat: Text.PlainText
                        text: [older.modelData.summary === root.n?.summary && older.modelData.body !== "" ? "" : older.modelData.summary, MobileNotes.plain(older.modelData.body)].filter(w => w).join("  ")
                        color: PhoneLook.ink; font.family: PhoneLook.font; font.pixelSize: root.theme.fs(PhoneLook.text.small)
                    }
                    MouseArea { anchors.fill: parent; onClicked: root.act(older.modelData) }
                }
            }
            Text {
                visible: !root.arriving && root.open && root.many > root.most
                text: "and " + (root.many - root.most) + " more"; color: PhoneLook.second
                font.family: PhoneLook.font; font.pixelSize: root.theme.fs(PhoneLook.text.label)
            }
        }
        // Count and time together: a finger's width, over the corner they stand in.
        MouseArea {
            visible: count.visible
            anchors { right: parent.right; top: parent.top }
            width: root.theme.px(96); height: Phone.touch
            Accessible.role: Accessible.Button
            Accessible.name: (root.open ? "Close " : "Show all from ") + root.name
            Accessible.onPressAction: root.folded()
            onClicked: { Haptics.play("tick"); root.folded() }
        }
    }
}
