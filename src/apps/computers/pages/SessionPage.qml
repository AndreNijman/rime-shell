import QtQuick
import "../../kit"
import "../"
import "../../../"
import "../../../mobile"
import "../format.js" as Format

// One agent: the end of what it has written, what was sent to it from here,
// and a reply.
AppPage {
    id: root
    property var app: null
    property string computer: ""
    property var session: 0
    property var started: 0
    readonly property var s: Link.session(root.computer, root.session, root.started)
    readonly property var c: Link.computer(root.computer) || ({ name: "", can: {}, phase: "off" })
    readonly property var me: ({ computer: root.computer, id: root.session, started: root.started })
    readonly property bool live: root.s !== null && root.s.live && root.c.phase === "up"
    readonly property bool mine: Link.tail !== null && Link.tail.computer === root.computer && Link.tail.id === root.session
    readonly property string key: Link.key(root.computer, root.session, root.started)
    readonly property var sent: Link.sent[root.key] || []
    property bool menu: false
    property bool sure: false
    title: root.s ? root.s.name : "Agent"
    subtitle: root.s ? Format.sessionLine(root.s, Date.now()) : "It is not on the computer any more"
    fixed: true
    onShownChanged: {
        Link.ask("near", { computer: root.shown ? root.computer : "" })
        Link.ask("watch", root.shown ? root.me : {})
    }
    function act(verb, more) { root.menu = false; Link.ask(verb, Object.assign({}, root.me, more), root.told) }
    function send() {
        const t = reply.text
        Link.ask("reply", Object.assign({}, root.me, { text: t }), (ok, m) => {
            if (!ok) return root.say(m, true)
            if (t !== "") Link.wrote(root.key, t)
            if (reply.text === t) reply.text = ""
        })
    }

    // What was sent from here, at the right.
    component Sent: Column {
        id: said
        property var list: []
        width: parent.width; spacing: root.theme.px(8)
        Repeater {
            model: said.list.length
            delegate: Rectangle {
                required property int index
                anchors.right: parent.right
                width: text.width + root.theme.px(30); height: text.height + root.theme.px(20)
                radius: root.theme.px(PhoneLook.corner.bubble); color: PhoneLook.dark ? PhoneLook.pageHigh : PhoneLook.pageButton
                Line { id: text; anchors.centerIn: parent; width: Math.min(implicitWidth, said.width * 0.78); size: PhoneLook.text.entry; text: said.list[index].text; color: PhoneLook.dark ? PhoneLook.pageInk : PhoneLook.pageButtonInk }
            }
        }
    }

    middle: [
        Item {
            id: about
            x: root.side; width: parent.width - 2 * x; height: root.theme.px(48)
            Note { anchors { left: parent.left; right: term.left; rightMargin: root.theme.px(12); verticalCenter: parent.verticalCenter } elide: Text.ElideRight; wrapMode: Text.NoWrap
                   text: root.s ? root.s.agent + (root.s.place ? " in " + root.s.place : "") + " on " + root.c.name : "" }
            PillButton { id: term; anchors { right: parent.right; verticalCenter: parent.verticalCenter } plain: true; label: "Terminal"; name: "Open its terminal"; enabled: root.live
                         onTapped: root.app.go("TermPage", { computer: root.computer, session: root.session, started: root.started }) }
        },
        Flickable {
            id: out
            property bool following: true
            anchors { fill: parent; topMargin: about.height }
            contentHeight: Math.max(height, all.height); contentWidth: width
            boundsBehavior: Flickable.StopAtBounds; clip: true
            onMovementEnded: following = contentY >= contentHeight - height - 4
            onContentHeightChanged: if (following) contentY = contentHeight - height
            onHeightChanged: if (following) contentY = contentHeight - height
            Column {
                id: all
                x: root.side; width: out.width - 2 * x; y: parent.height - height
                spacing: root.theme.px(14); bottomPadding: root.theme.px(4)
                Sent { visible: list.length > 0; list: root.sent.filter(s => s.answered) }
                Line { id: words; width: parent.width; visible: text !== ""; mono: true; size: PhoneLook.text.label; wrapMode: Text.Wrap; lineHeight: 1.2; text: root.mine ? Link.tail.lines.join("\n") : "" }
                Sent { visible: list.length > 0; list: root.sent.filter(s => !s.answered) }
            }
        },
        Line {
            anchors.centerIn: parent; width: parent.width - root.theme.px(80); horizontalAlignment: Text.AlignHCenter; quiet: true
            visible: words.text === "" && root.sent.length === 0
            text: root.c.can.tail === false ? "Open the terminal to see what it says." : root.s === null ? "This agent is gone." : "It has written nothing yet."
        },
        // What can be done to it, over what it wrote.
        Rectangle {
            anchors { fill: parent; bottomMargin: -root.theme.px(12) } color: PhoneLook.page; opacity: root.menu ? 0.7 : 0; visible: opacity > 0
            Behavior on opacity { NumberAnimation { duration: Motion.fadeIn } }
            MouseArea { anchors.fill: parent; enabled: root.menu; onClicked: root.menu = false }
        },
        Card {
            visible: root.menu
            onVisibleChanged: root.sure = false
            pad: root.theme.px(6)
            anchors { left: parent.left; right: parent.right; bottom: parent.bottom; leftMargin: root.side; rightMargin: root.side }
            MouseArea { width: 1; height: 1 }
            Group {
                width: parent.width
                Item {
                    width: parent.width; height: root.theme.px(70); visible: root.c.can.rename === true
                    Field { id: name; anchors.verticalCenter: parent.verticalCenter; width: parent.width; color: PhoneLook.pageHigh; hint: "A name for it"; text: root.s && root.s.own_name || ""; spare: ren.width + root.theme.px(30) }
                    PillButton { id: ren; anchors { right: parent.right; rightMargin: root.theme.px(16); verticalCenter: parent.verticalCenter } plain: true; label: "Rename"; onTapped: root.act("rename", { name: name.text }) }
                }
                Row2 { width: parent.width; opens: false; label: "Interrupt"; detail: "As Ctrl+C would"; onTapped: root.act("signal", { signal: "int" }) }
                Row2 {
                    readonly property bool paused: root.s !== null && root.s.paused
                    width: parent.width; opens: false; label: paused ? "Resume" : "Pause"
                    onTapped: root.act("signal", { signal: paused ? "cont" : "stop" })
                }
                Row2 { width: parent.width; opens: false; label: root.sure ? "Tap again to stop it" : "Stop this agent"; labelInk: PhoneLook.appAccent
                       onTapped: { if (root.sure) root.act("signal", { signal: "term" }); else root.sure = true } }
            }
        }
    ]
    bar: [
        PillButton { id: t; anchors.bottom: parent.bottom; width: root.theme.px(54); glyph: "more"; name: "What can be done to it"; fill: root.menu ? PhoneLook.pageHigh : PhoneLook.pageRaised; enabled: root.live
                     onTapped: root.menu = !root.menu },
        GrowField { id: reply; anchors.bottom: parent.bottom; width: parent.width - 2 * (t.width + parent.spacing); hint: "Reply"; enabled: root.live },
        PillButton { anchors.bottom: parent.bottom; width: root.theme.px(54); strong: true; glyph: reply.text === "" ? "enter" : "up"; name: reply.text === "" ? "Press Enter" : "Send"; enabled: root.live; onTapped: root.send() }
    ]
}
