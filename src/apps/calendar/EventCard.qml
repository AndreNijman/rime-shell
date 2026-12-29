import QtQuick
import "../kit"
import "../../"
import "../../mobile"
import "calendar.js" as Cal

// One thing on, as a card. A block at its foot is an hour. `next` is the page's one coloured block.
Rectangle {
    id: root
    readonly property ThemeSet theme: Phone.theme
    property var event: ({})
    property int day: 0
    property bool next: false
    property bool over: false
    signal tapped()

    readonly property real hours: root.event.allDay || Cal.first(root.event) !== Cal.last(root.event) ? 0 : (root.event.end - root.event.start) / Cal.HOUR
    // As many as there is room for; a longer one keeps its blocks and they get narrower.
    readonly property real each: Math.min(root.theme.px(44), (root.width - 2 * root.theme.px(22)) / Math.max(1, Math.ceil(root.hours)) - root.theme.px(2))
    readonly property color ink: root.next ? PhoneLook.blockInk : root.over || root.event.cancelled ? PhoneLook.pageSecond : PhoneLook.pageInk

    height: root.hours > 0 ? Math.max(root.theme.px(136), words.y + words.height + root.theme.px(12 + 44)) : words.height + 2 * words.y
    radius: root.theme.px(root.next ? PhoneLook.corner.card : PhoneLook.corner.group)
    color: root.next ? PhoneLook.block : PhoneLook.pageRaised
    Accessible.role: Accessible.Button; Accessible.name: root.event.title + ", " + second.text; Accessible.onPressAction: root.tapped()

    scale: area.pressed && area.containsMouse && !Motion.reduced ? 0.97 : 1
    Behavior on scale { Soft { duration: area.pressed ? Motion.softPress : Motion.softLift } }

    Column {
        id: words
        x: root.theme.px(22); y: root.theme.px(20); width: parent.width - 2 * x
        spacing: root.theme.px(5)
        Line { width: parent.width; text: root.event.title || "Untitled"; size: 23; weight: 600; lineHeight: 1.08; color: root.ink; font.letterSpacing: -0.02 * root.theme.fs(23); font.strikeout: !!root.event.cancelled
               maximumLineCount: 2; elide: Text.ElideRight }
        Line {
            id: second
            width: parent.width; size: PhoneLook.text.small; quiet: true; color: root.next ? PhoneLook.blockSecond : PhoneLook.pageSecond; maximumLineCount: 1; elide: Text.ElideRight
            text: [Cal.when(root.event, root.day, Time.use24h), root.event.cancelled ? "cancelled" : root.event.answer === "none" ? "you are invited" : root.event.answer === "no" ? "you said no" : root.event.answer === "maybe" ? "maybe" : "", root.event.place].filter(w => w).join(", ")
        }
    }
    Row {
        anchors { right: parent.right; rightMargin: root.theme.px(22); bottom: parent.bottom }
        spacing: root.theme.px(2)
        Repeater {
            model: Math.ceil(root.hours - 0.01)
            Rectangle {
                required property int index
                width: Math.max(root.theme.px(4), Math.min(1, root.hours - index) * root.each); height: root.theme.px(44)
                topLeftRadius: Math.min(root.theme.px(8), width / 2); topRightRadius: topLeftRadius
                color: root.next ? Qt.alpha(PhoneLook.blockInk, 0.22) : PhoneLook.pageHigh
            }
        }
    }
    MouseArea { id: area; anchors.fill: parent; onClicked: root.tapped() }
}
