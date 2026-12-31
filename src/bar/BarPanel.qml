import QtQuick
import "../"
import "../components/controls"

// What every panel of the new top bar is. A file in panels/ whose root is a
// BarPanel, named in one of the lists beside it (panels/right.js and so on),
// is a panel; see panels/README.md.
//
// Its children are set under each other in a column. Whatever should arrive on
// its own (a tile, a row, a card) is a BarPart, or something made of one.
FocusScope {
    id: root
    readonly property ThemeSet theme: ThemeSet { scale: Theme.factorForSize(Screen.width, Screen.height) }
    readonly property real k: root.theme.scale

    default property alias content: column.data
    property real   panelWidth: root.theme.px(360)
    property real   gap: root.theme.px(10)
    property string title: ""            // what a screen reader calls it
    property Item   focusItem: null      // takes the keyboard on opening (a search field)

    // Set by the slot (BarSlot.qml).
    property string screenName: ""
    property var    bar: null            // this output's BarWindow
    property var    body: null           // the black round it (BarBody)
    property string key: ""
    property bool   shown: false         // in front of a person now: gate polls and scans on it
    property real   maxHeight: 10000     // a longer panel scrolls inside itself
    property var    pad: ({ top: 0, side: 0, bottom: 0 })
    property bool   ownFade: false       // it fades its own parts on closing; what travels stays
    property bool   steady: false        // a click beside it does not close it just now
    signal opened()                      // about to be seen; start from the beginning here
    signal closed()                      // gone

    readonly property bool isBarPanel: true
    readonly property real contentWidth: root.width - 2 * root.pad.side
    readonly property real fullHeight: Math.min(root.maxHeight, column.implicitHeight + root.pad.top + root.pad.bottom)

    // ── The parts' arrival ───────────────────────────────────────────────────
    // Seconds since the panel began to show; BarPart reads it. At rest it is
    // past every part and nothing is bound to a running clock.
    property real clock: 100
    property var  entry: ({ ox: -1, dx: 0, dy: -14, wait: 0.035 })
    signal arriving()

    Accessible.role: Accessible.Dialog
    Accessible.name: root.title
    height: root.fullHeight
    clip: column.implicitHeight + root.pad.top + root.pad.bottom > root.maxHeight + 1

    Column {
        id: column
        x: root.pad.side; y: root.pad.top
        width: root.contentWidth
        spacing: root.gap
    }

    // ── The keyboard ─────────────────────────────────────────────────────────
    // Tab walks as anywhere. An arrow the focused thing has no use for moves to
    // the nearest thing that way.
    function targets() {
        const out = [], walk = it => {
            for (const c of it.children) {
                if (!c.visible || !c.enabled) continue
                if (c.activeFocusOnTab) out.push(c)
                walk(c)
            }
        }
        walk(column)
        return out
    }
    function step(dx, dy) {
        const all = root.targets()
        if (all.length === 0) return false
        const now = all.find(c => c.activeFocus)
        if (!now) { all[dy < 0 || dx < 0 ? all.length - 1 : 0].forceActiveFocus(Qt.TabFocusReason); return true }
        const at = c => { const p = c.mapToItem(root, 0, 0); return { l: p.x, r: p.x + c.width, t: p.y, b: p.y + c.height, x: p.x + c.width / 2, y: p.y + c.height / 2 } }
        const a = at(now)
        let best = null, least = Infinity
        for (const c of all) {
            if (c === now) continue
            const b = at(c), on = dx ? (b.x - a.x) * dx : (b.y - a.y) * dy
            if (on <= 1) continue
            // How far to the side it lies: nothing while the two overlap.
            const side = dx ? Math.max(0, b.t - a.b + 1, a.t - b.b + 1) : Math.max(0, b.l - a.r + 1, a.l - b.r + 1)
            const cost = on + side * 4 + Math.abs(dx ? b.y - a.y : b.x - a.x) * 0.1
            if (cost < least) { least = cost; best = c }
        }
        if (!best) return false
        best.forceActiveFocus(Qt.TabFocusReason)
        return true
    }
    Keys.onPressed: function (event) {
        InputModality.key(event)
        const d = { [Qt.Key_Left]: [-1, 0], [Qt.Key_Right]: [1, 0], [Qt.Key_Up]: [0, -1], [Qt.Key_Down]: [0, 1] }[event.key]
        event.accepted = d !== undefined && root.step(d[0], d[1])
    }
}
