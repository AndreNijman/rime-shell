import QtQuick
import "../"
import "osklayout.js" as Layout

// The keys. One touch area under all of them decides what each finger is on, so
// a second thumb can land before the first is up, and the gaps between keys
// still type. Says what was typed; who it goes to is the caller's business (the
// focused app, or the lock screen's own password).
Item {
    id: root

    readonly property ThemeSet theme: Phone.theme
    property string purpose: "text"
    property bool control: false
    // On the lock's flat colour, not on the keyboard's own.
    property bool onFlat: false
    readonly property color _key:   root.onFlat ? PhoneLook.surface : Theme.surfaceHigh
    readonly property color _other: root.onFlat ? PhoneLook.raised : Theme.surfaceRaised
    readonly property color _ink:   root.onFlat ? PhoneLook.ink : Theme.textPrimary
    readonly property color _small: root.onFlat ? PhoneLook.second : Theme.textSecondary
    readonly property color _lit:   root.onFlat ? PhoneLook.lit : Theme.active
    readonly property color _litInk: root.onFlat ? PhoneLook.litInk : Theme.onAccent
    property string page: Layout.startPage(root.purpose)
    property string shift: ""           // "" | "once" | "lock"
    property var sticky: []             // ctrl and alt, for the next key
    signal typed(string text)
    signal key(string name, var mods)
    signal pushedDown()                 // a finger down across the keys: enough of them

    readonly property int rowHeight: root.theme.px(52)
    implicitHeight: (root.control ? 5 : 4) * root.rowHeight + root.theme.px(8)
    readonly property var keys: Layout.place(root.page, root.purpose, root.control, root.width, root.height - root.theme.px(8))

    function reset() {
        root.page = Layout.startPage(root.purpose)
        root.shift = ""; root.sticky = []; root.alts = null; area.held = ({}); root.down = []
    }
    onPurposeChanged: root.reset()

    readonly property bool upper: root.shift !== ""
    function out(k) { return root.upper ? k.upper : k.label }

    function send(ch) {
        if (root.sticky.length > 0) { root.key(ch, root.sticky); root.sticky = [] }
        else root.typed(ch)
        if (root.shift === "once") root.shift = ""
    }
    function act(k) {
        switch (k.kind) {
        case "char":  root.send(root.out(k)); break
        case "space": if (root.sticky.length > 0) root.special("space"); else root.typed(" "); break
        case "enter": root.special("Return"); break
        case "page":  root.page = root.page === "letters" ? "symbols" : "letters"; break
        case "more":  root.page = root.page === "more" ? "symbols" : "more"; break
        case "shift": {
            const now = Date.now()
            root.shift = root.shift === "lock" ? "" : now - root._shiftAt < 350 ? "lock" : root.shift === "once" ? "" : "once"
            root._shiftAt = now
            break
        }
        case "ctrl": case "alt":
            root.sticky = root.sticky.indexOf(k.kind) >= 0 ? root.sticky.filter(m => m !== k.kind) : root.sticky.concat([k.kind])
            break
        default: root.special(k.kind)
        }
    }
    property real _shiftAt: 0
    function special(name) {
        const mods = Layout.mods(name, root.sticky, root.shift, root.control)
        root.key(name, mods)
        root.sticky = []
        if (mods.indexOf("shift") >= 0 && root.shift === "once") root.shift = ""
    }

    // The keys under fingers, by index, for drawing.
    property var down: []
    // { x, y, w, chars, at }: the accents of a held key.
    property var alts: null

    MultiPointTouchArea {
        id: area
        anchors.fill: parent
        // point id → { i: the key, k: it, x0, y0: where it began, x, used, cursor, pushed }
        property var held: ({})

        function show() { root.down = Object.values(held).filter(h => !h.cursor && !h.pushed).map(h => h.i) }
        function finish(id) {
            const h = held[id]
            if (!h) return
            delete held[id]
            if (root.alts && root.alts.id === id) {
                const c = root.alts.chars[root.alts.at]
                root.alts = null
                root.send(c)
            } else if (h.pushed) {
                // Only now that it is up: a window that goes from under a finger
                // never hears of its end, and the next touch is lost.
                root.pushedDown()
            } else if (!h.used) root.act(h.k)
        }
        onPressed: points => {
            for (const p of points) {
                // The next key is down: the one before it is typed now.
                for (const id of Object.keys(held)) if (held[id].k.kind === "char") finish(id)
                const i = Layout.keyAt(root.keys, p.x, p.y)
                if (i < 0) continue
                const k = root.keys[i]
                Haptics.play("key")
                held[p.pointId] = { i: i, k: k, x: p.x, x0: p.x, y0: p.y, used: false, cursor: false, pushed: false, page: root.page }
                if (k.kind === "backspace") { root.special("BackSpace"); held[p.pointId].used = true; repeat.interval = 400; repeat.restart() }
                else hold.restart()
            }
            show()
        }
        onUpdated: points => {
            for (const p of points) {
                const h = held[p.pointId]
                if (!h) continue
                h.pushed = false
                if (root.alts && root.alts.id === String(p.pointId)) {
                    const n = root.alts.chars.length
                    root.alts = Object.assign({}, root.alts, { at: Math.max(0, Math.min(n - 1, Math.floor((p.x - root.alts.x) / root.alts.w))) })
                } else if (!h.cursor && p.y - h.y0 > root.theme.px(68) && p.y - h.y0 > 2 * Math.abs(p.x - h.x0)) {
                    h.pushed = true
                } else if (h.k.kind === "space") {
                    // Slid along the space bar, the finger moves the cursor.
                    const step = root.theme.px(10)
                    if (!h.cursor && Math.abs(p.x - h.x) < root.theme.px(18)) continue
                    if (!h.cursor) { h.cursor = true; h.used = true; h.x = p.x }
                    while (p.x - h.x >= step) { root.key("Right", []); h.x += step; Haptics.play("key") }
                    while (h.x - p.x >= step) { root.key("Left", []); h.x -= step; Haptics.play("key") }
                } else if (h.k.kind === "char") {
                    // It is the key the finger leaves that counts.
                    const i = Layout.keyAt(root.keys, p.x, p.y)
                    if (i !== h.i && i >= 0 && root.keys[i].kind === "char") { h.i = i; h.k = root.keys[i]; hold.restart() }
                }
            }
            show()
        }
        onReleased: points => { for (const p of points) finish(String(p.pointId)); show() }
        onCanceled: points => { for (const p of points) delete held[p.pointId]; root.alts = null; show() }
    }
    Timer {
        id: repeat
        onTriggered: {
            if (!Object.values(area.held).some(h => h.k.kind === "backspace")) return
            root.key("BackSpace", [])
            interval = 55
            restart()
        }
    }
    Timer {
        id: hold
        interval: 420
        onTriggered: {
            for (const id of Object.keys(area.held)) {
                const h = area.held[id]
                if (h.used || h.pushed || h.k.kind !== "char" || h.k.alts === "") continue
                const w = root.theme.px(42)
                const fan = Layout.fan(root.upper ? h.k.alts.toUpperCase() : h.k.alts, h.k.x + h.k.width / 2, w, root.width, root.theme.px(6))
                Haptics.play("tick")
                root.alts = { id: id, chars: fan.chars, x: fan.x, w: w, y: Math.max(0, h.k.y - root.rowHeight), at: fan.at }
                return
            }
        }
    }

    Repeater {
        model: root.keys
        Item {
            id: cap
            required property var modelData
            required property int index
            readonly property string kind: modelData.kind
            readonly property bool char: kind === "char"
            readonly property bool pressed: root.down.indexOf(index) >= 0
            readonly property bool on: kind === "shift" ? root.upper : root.sticky.indexOf(kind) >= 0
            x: modelData.x; y: modelData.y; width: modelData.width; height: modelData.height

            Accessible.role: Accessible.Button
            Accessible.name: char ? root.out(modelData) : ({ shift: "Shift", backspace: "Backspace", space: "Space", enter: "Enter",
                page: "Letters or symbols", more: "More symbols", ctrl: "Control", alt: "Alt" })[kind] ?? kind
            Accessible.onPressAction: if (kind === "backspace") root.special("BackSpace"); else root.act(modelData)

            Rectangle {
                anchors { fill: parent; leftMargin: root.theme.px(2.5); rightMargin: root.theme.px(2.5)
                          topMargin: root.theme.px(4); bottomMargin: root.theme.px(4) }
                radius: cap.kind === "enter" || cap.kind === "space" ? height / 2 : root.theme.px(10)
                color: cap.pressed || cap.on || cap.kind === "enter" ? root._lit
                     : cap.char || cap.kind === "space" ? root._key : root._other
                Text {
                    anchors.centerIn: parent
                    readonly property string glyph: ({ backspace: "󰁮", enter: "󰌑",
                        shift: root.shift === "lock" ? "󰘲" : "󰘶" })[cap.kind] ?? ""
                    text: glyph !== "" ? glyph : cap.char ? root.out(cap.modelData) : cap.modelData.label
                    color: cap.pressed || cap.on || cap.kind === "enter" ? root._litInk : root._ink
                    font.family: glyph !== "" ? Theme.fontIcon : PhoneLook.font
                    font.pixelSize: cap.char || glyph !== "" ? root.theme.fs(22) : root.theme.fs(14)
                }
                Text {
                    visible: text !== ""
                    anchors { right: parent.right; top: parent.top; rightMargin: root.theme.px(4); topMargin: root.theme.px(1) }
                    text: cap.modelData.digit; color: cap.pressed ? root._litInk : root._small
                    font.family: PhoneLook.font; font.pixelSize: root.theme.fs(11)
                }
            }
        }
    }
    Rectangle {
        visible: root.alts !== null
        x: root.alts ? root.alts.x : 0; y: root.alts ? root.alts.y : 0
        width: root.alts ? root.alts.w * root.alts.chars.length : 0; height: root.rowHeight
        radius: root.theme.px(14); color: root.onFlat ? PhoneLook.raised : Theme.surfaceSelected
        border.width: 1; border.color: Theme.outlineStrong
        Row {
            Repeater {
                model: root.alts ? root.alts.chars : []
                Rectangle {
                    required property string modelData
                    required property int index
                    width: root.alts ? root.alts.w : 0; height: root.rowHeight
                    radius: root.theme.px(14)
                    color: root.alts && index === root.alts.at ? root._lit : "transparent"
                    Text { anchors.centerIn: parent; text: parent.modelData
                           color: root.alts && parent.index === root.alts.at ? root._litInk : root._ink
                           font.family: PhoneLook.font; font.pixelSize: root.theme.fs(22) }
                }
            }
        }
    }
}
