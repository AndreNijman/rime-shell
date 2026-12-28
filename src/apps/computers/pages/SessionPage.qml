import QtQuick
import "../../kit"
import "../"
import "../../../"
import "../../../mobile"
import "../format.js" as Format

// One agent: the end of what it has said, and a reply.
AppPage {
    id: root
    gap: root.theme.px(13)
    property var app: null
    property string computer: ""
    property var session: 0
    property var started: 0
    readonly property var s: Link.session(root.computer, root.session, root.started)
    readonly property var c: Link.computer(root.computer) || ({ can: {}, phase: "off" })
    readonly property var me: ({ computer: root.computer, id: root.session, started: root.started })
    readonly property bool live: root.s !== null && root.s.live && root.c.phase === "up"
    readonly property bool mine: Link.tail !== null && Link.tail.computer === root.computer && Link.tail.id === root.session
    property bool menu: false
    property bool sure: false
    title: root.s ? root.s.name : "Session"
    subtitle: root.s ? Format.sessionLine(root.s, Date.now()) : "It is not on the computer any more"
    fixed: true
    onShownChanged: {
        Link.ask("near", { computer: root.shown ? root.computer : "" })
        Link.ask("watch", root.shown ? root.me : {})
    }
    function act(verb, more) { Link.ask(verb, Object.assign({}, root.me, more), root.told) }
    function send() {
        const t = reply.text
        Link.ask("reply", Object.assign({}, root.me, { text: t }), (ok, m) => { if (ok && reply.text === t) reply.text = ""; if (!ok) root.say(m, true) })
    }

    middle: [
        Rectangle {
            anchors { fill: parent; leftMargin: root.theme.px(12); rightMargin: root.theme.px(12); bottomMargin: root.theme.px(10) }
            radius: root.theme.px(24); color: PhoneLook.group; clip: true
            Flickable {
                id: out
                property bool following: true
                anchors { fill: parent; margins: root.theme.px(14) }
                contentHeight: Math.max(height, words.height); contentWidth: width
                boundsBehavior: Flickable.StopAtBounds; clip: true
                onMovementEnded: following = contentY >= contentHeight - height - 4
                onContentHeightChanged: if (following) contentY = contentHeight - height
                onHeightChanged: if (following) contentY = contentHeight - height
                Line {
                    id: words
                    y: parent.height - height; width: out.width; mono: true; size: 12; wrapMode: Text.WrapAnywhere; lineHeight: 1.15
                    text: root.mine ? Link.tail.lines.join("\n") : ""
                }
            }
            Line {
                anchors.centerIn: parent; width: parent.width - root.theme.px(60); horizontalAlignment: Text.AlignHCenter; quiet: true
                visible: words.text === ""
                text: root.c.can.tail === false ? "Open the terminal to see what it says." : root.s === null ? "This session is gone." : "Nothing to show yet"
            }
        },
        TouchButton {
            anchors { right: parent.right; rightMargin: root.theme.px(20); top: parent.top; topMargin: root.theme.px(8) }
            glyph: "󰆍"; label: "Terminal"; name: "Open its terminal"; fill: Theme.surfaceSelected; enabled: root.live; visible: !root.menu
            onTapped: root.app.go("TermPage", { computer: root.computer, session: root.session, started: root.started })
        },
        // What can be done to it, over its output.
        Rectangle {
            anchors.fill: parent; color: Theme.background; opacity: root.menu ? 0.6 : 0; visible: opacity > 0
            Behavior on opacity { NumberAnimation { duration: Motion.fadeIn } }
            MouseArea { anchors.fill: parent; enabled: root.menu; onClicked: root.menu = false }
        },
        Card {
            visible: root.menu
            onVisibleChanged: root.sure = false
            anchors { left: parent.left; right: parent.right; bottom: parent.bottom; margins: root.theme.px(12) }
            SheetRow { width: parent.width; glyph: "󰓛"; label: "Interrupt"; detail: "As Ctrl+C would"; onTapped: { root.menu = false; root.act("signal", { signal: "int" }) } }
            SheetRow {
                readonly property bool paused: root.s !== null && root.s.paused
                width: parent.width; glyph: paused ? "󰐊" : "󰏤"; label: paused ? "Resume" : "Pause"
                onTapped: { root.menu = false; root.act("signal", { signal: paused ? "cont" : "stop" }) }
            }
            Row {
                width: parent.width; visible: root.c.can.rename === true; spacing: root.theme.px(8)
                Field { id: name; width: parent.width - ren.width - parent.spacing; hint: "A name for it"; text: root.s && root.s.own_name || "" }
                PillButton { id: ren; label: "Rename"; onTapped: { root.menu = false; root.act("rename", { name: name.text }) } }
            }
            SheetRow { width: parent.width; glyph: "󰅖"; label: root.sure ? "Tap again to stop it" : "Stop this agent"; ink: Theme.danger
                       onTapped: { if (!root.sure) { root.sure = true; return } root.menu = false; root.act("signal", { signal: "term" }) } }
        }
    ]
    bar: [
        TouchButton { id: t; anchors.bottom: parent.bottom; width: root.theme.px(52); height: width; glyph: "󰇙"; name: "What can be done to it"; fill: root.menu ? Theme.surfaceSelected : PhoneLook.pageRaised; enabled: root.live
                      onTapped: root.menu = !root.menu },
        GrowField { id: reply; anchors.bottom: parent.bottom; width: parent.width - 2 * (t.width + parent.spacing); hint: "Reply"; enabled: root.live },
        TouchButton { anchors.bottom: parent.bottom; width: root.theme.px(52); height: width; glyph: reply.text === "" ? "󰌑" : "󰁝"; name: reply.text === "" ? "Press Enter" : "Send"
                      fill: PhoneLook.pageButton; ink: PhoneLook.pageButtonInk; enabled: root.live; onTapped: root.send() }
    ]
}
