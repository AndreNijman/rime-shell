import QtQuick
import "../kit"
import "../../"
import "../../mobile"

// What agents wait to be allowed to do, one card under the other. The first is
// the page's one coloured block, and one nobody can answer now, because its
// computer is out of reach, never is. An answered one leaves sideways, the others
// close up behind it, and then the next one is the first.
Item {
    id: root
    property var list: []               // Format.waiting()'s
    property bool named: true
    property bool shown: false          // somebody looks at the page: only then does anything move
    signal opened(var item)
    signal told(bool ok, string message)

    readonly property bool lively: root.shown && !Motion.reduced
    readonly property int gap: Phone.theme.px(PhoneLook.gap)
    implicitHeight: column.implicitHeight
    visible: cards.count > 0

    // A card that has moved, or is about to, is not where the finger thought.
    onYChanged: root.unsettled()
    signal unsettled()

    // One row for each question, by whose it is: one whose words changed is the
    // same row, with a new question in it.
    ListModel { id: cards }
    property string _first: ""
    function _who(w) { return w.computer + " " + w.ask.id }
    function _pick() {
        for (let i = 0; i < cards.count; i++) if (!cards.get(i).gone && JSON.parse(cards.get(i).item).up) { root._first = cards.get(i).who; return }
        root._first = ""
    }
    function _find(who) { for (let i = 0; i < cards.count; i++) if (cards.get(i).who === who && !cards.get(i).leaving) return i; return -1 }
    onListChanged: root._match()
    Component.onCompleted: root._match()
    function _match() {
        const now = root.list.map(root._who)
        for (let i = cards.count - 1; i >= 0; i--) {
            const c = cards.get(i)
            if (c.leaving || now.indexOf(c.who) >= 0) continue
            if (root.lively) cards.setProperty(i, "leaving", true)
            else cards.remove(i)
        }
        let at = 0
        for (const w of root.list) {
            while (at < cards.count && cards.get(at).leaving) at++
            const who = root._who(w), item = JSON.stringify(w), i = root._find(who)
            if (i < 0) cards.insert(at, { who: who, item: item, leaving: false, gone: false })
            else {
                if (i !== at) cards.move(i, at, 1)
                if (cards.get(at).item !== item) cards.setProperty(at, "item", item)
            }
            at++
        }
        root._pick()
    }
    function _left(who) {
        for (let i = 0; i < cards.count; i++) if (cards.get(i).leaving && cards.get(i).who === who) { cards.remove(i); break }
        root._pick()
    }

    Column {
        id: column
        width: parent.width
        Repeater {
            model: cards
            delegate: Item {
                id: place
                required property int index
                required property string who
                required property string item
                required property bool leaving
                // How much of its room it has.
                property real room: 1
                width: column.width; height: Math.round(room * (card.implicitHeight + root.gap))
                onYChanged: card.unsettle()
                onLeavingChanged: if (leaving) leave.start()
                Component.onCompleted: if (root.lively) { room = 0; come.start() }
                Soft { id: come; target: place; property: "room"; to: 1 }
                SequentialAnimation {
                    id: leave
                    ParallelAnimation {
                        Soft { target: card; property: "x"; to: root.theme.px(90); duration: Motion.softLeave }
                        Soft { target: card; property: "opacity"; to: 0; duration: Motion.softLeave }
                    }
                    ScriptAction { script: { for (let i = 0; i < cards.count; i++) if (cards.get(i).who === place.who && cards.get(i).leaving) cards.setProperty(i, "gone", true); root._pick() } }
                    Soft { target: place; property: "room"; to: 0; duration: Motion.softGap }
                    ScriptAction { script: Qt.callLater(root._left, place.who) }
                }
                Connections { target: root; function onUnsettled() { card.unsettle() } }
                ApprovalCard {
                    id: card
                    width: parent.width
                    y: come.running ? -root.theme.px(14) * (1 - place.room) : 0
                    opacity: come.running ? place.room : 1
                    enabled: !place.leaving
                    block: place.who === root._first
                    named: root.named
                    item: JSON.parse(place.item)
                    onOpened: root.opened(item)
                    onTold: (ok, message) => root.told(ok, message)
                }
            }
        }
    }
    readonly property ThemeSet theme: Phone.theme
}
