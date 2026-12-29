import QtQuick
import "../../"
import "../../mobile"

// An app's pages, one sliding over the other, which gives way a little. On a
// spring: going back while a page still comes turns it round where it is. Back
// is a button on every page and the shell's side swipe: the page comes with the
// finger where the app says who it is (appId), and otherwise goes on Alt+Left.
FocusScope {
    id: app

    // Where the pages are, and what each is told: its app, for `go` and `back`.
    // The folder is written as seen from here, such as "../store/pages": an
    // address from Qt.resolvedUrl is a different one to the engine, and the
    // pages would get singletons of their own.
    property string folder: ""
    property var owner: null
    property alias appId: side.appId
    // Whether a person is looking at the app.
    property bool inFront: true
    // Back was asked for on the first page.
    signal bottomed()
    // How many there are, with one on its way out.
    readonly property int depth: pages.count
    // Whether the first page is open to be read: what covers it has all but gone.
    readonly property bool bare: app.topIndex === 0 && (stack.count < 2 || stack.itemAt(1) === null || stack.itemAt(1).off > 0.96)
    // The names of the pages, the one in front last.
    function names() { const out = []; for (let i = 0; i < pages.count; i++) if (!pages.get(i).leaving) out.push(pages.get(i).name); return out }
    function moving() { for (let i = 0; i < stack.count; i++) { const o = stack.itemAt(i); if (o && (o.off > 0 || o.changing)) return true } return false }

    // Start again from `name`, or from nothing.
    function reset(name, args) {
        app.topIndex = -1
        pages.clear()
        if (name !== "") pages.append({ name: name, args: JSON.stringify(args || {}), leaving: false })
        app._settle()
    }

    // Where the focus goes when nothing is being typed into. The app itself would
    // hand it straight back to the last field.
    Item { id: nowhere; focus: true; Item { id: still } }

    // Later, once an old page is really gone: any sooner and the keyboard stays up.
    function rest() { Qt.callLater(app._rest) }
    // Twice: Qt tells the compositor of a change by what had the focus before
    // it, so after one the keyboard would stay up over nothing.
    function _rest() { nowhere.forceActiveFocus(); still.forceActiveFocus() }

    ListModel { id: pages }
    // The page in front: the last one that is not on its way out.
    property int topIndex: -1
    function _settle() {
        let i = pages.count - 1
        while (i > 0 && pages.get(i).leaving) i--
        app.topIndex = i
    }

    function go(name, args) {
        const top = app.topIndex >= 0 ? pages.get(app.topIndex) : null
        const a = JSON.stringify(args || {})
        // A second tap before the page has come is the same tap.
        if (top && top.name === name && top.args === a) return
        app._rest()
        pages.append({ name: name, args: a, leaving: false })
        app._settle()
    }
    // speed: what a finger gave it, widths a second.
    function back(speed) {
        for (let i = pages.count - 1; i > 0; i--)
            if (!pages.get(i).leaving) { app._rest(); stack.itemAt(i).thrown = speed ?? 0; pages.setProperty(i, "leaving", true); app._settle(); return true }
        app.bottomed()
        return false
    }
    function home() { for (let i = pages.count - 1; i > 0; i--) pages.setProperty(i, "leaving", true); app._settle() }
    // Put another page where this one is.
    function swap(name, args) {
        const under = pages.count - 1
        app.go(name, args)
        if (under > 0) pages.setProperty(under, "leaving", true)
    }

    Shortcut { sequences: ["Alt+Left", "Back"]; context: Qt.ApplicationShortcut; onActivated: app.back() }

    // The page under the finger. It is let go of by what became of it: another
    // page may have come meanwhile, or this one gone.
    property Item _held: null
    SideSwipe {
        id: side
        deep: Math.max(0, app.topIndex)
        picture: app.topIndex >= 0 && (stack.itemAt(app.topIndex)?.coloured ?? false)
        onAt: part => {
            if (!app._held && app.topIndex > 0) {
                app._held = stack.itemAt(app.topIndex)
                app._held.caught = app._held.off
                stack.itemAt(app.topIndex - 1).covered = false
            }
            if (app._held && app._held.front) app._held.follow(part)
        }
        onEnd: (go, speed) => {
            const page = app._held
            app._held = null
            if (go) app.back(speed)
            else if (page && page.front) page.stay(speed)
        }
    }

    Rectangle { anchors.fill: parent; color: PhoneLook.page }

    Repeater {
        id: stack
        model: pages
        // A page is not drawn once the one in front has arrived over it.
        function cover() { for (let i = 0; i < app.topIndex; i++) if (stack.itemAt(i)) stack.itemAt(i).covered = stack.itemAt(app.topIndex).off === 0 }
        delegate: Item {
            id: holder
            required property int index
            required property string name
            required property string args
            required property bool leaving
            readonly property bool front: holder.index === app.topIndex
            // A page with tabs is on its way between them.
            readonly property bool coloured: loader.item?.coloured ?? false
            readonly property bool changing: loader.item?.moving ?? false
            width: app.width; height: app.height
            // 0 in place, 1 off to the right.
            // The end of a spring is long and slow: the last two units are not
            // waited for, or a sliver of the page beneath stays at the edge.
            readonly property real off: glide.value * app.width < 2 ? 0 : glide.value
            // How far the page above has come over this one.
            readonly property real under: { const over = holder.index + 1 < stack.count ? stack.itemAt(holder.index + 1) : null; return over ? 1 - over.off : 0 }
            x: Motion.reduced ? 0 : Math.round((holder.off - 0.24 * holder.under * (1 - holder.off)) * app.width)
            opacity: Motion.reduced ? 1 - holder.off : 1
            Behavior on opacity { enabled: Motion.reduced; NumberAnimation { duration: Motion.softPageOut } }
            // A covered page is not drawn once the one above has arrived.
            property bool covered: false
            visible: !holder.covered
            Glide {
                id: glide
                Component.onCompleted: hold(holder.index > 0 ? 1 : 0)
                onSettled: { if (holder.leaving) Qt.callLater(app._gone); else stack.cover() }
            }
            property real thrown: 0
            property real caught: 0         // still on its way in when the finger came
            function follow(part) { glide.hold(Math.min(1, holder.caught + part)) }
            function stay(speed) { glide.run(0, speed) }
            onLeavingChanged: if (leaving) { if (holder.thrown !== 0) glide.run(1, holder.thrown); else glide.run(1) }
            onFrontChanged: if (holder.front) holder.covered = false
            Rectangle { anchors.fill: parent; color: PhoneLook.page }
            MouseArea { anchors.fill: parent }          // nothing falls through to the page beneath
            Loader {
                id: loader
                anchors.fill: parent
                Component.onCompleted: setSource(app.folder + "/" + holder.name + ".qml", JSON.parse(holder.args))
                // Built first, then moved.
                onStatusChanged: if (status !== Loader.Loading && status !== Loader.Null && holder.index > 0) Qt.callLater(() => { if (!holder.leaving) glide.run(0) })
                onLoaded: {
                    item.app = app.owner
                    item.shown = Qt.binding(() => holder.front && app.inFront)
                    item.back.connect(app.back)
                }
            }
            // A page that is not in front takes no taps, and looks no different for
            // it. The way back is still one while its page goes: two quick taps
            // are two pages.
            MouseArea {
                anchors.fill: parent; visible: !holder.front
                onClicked: event => { if (holder.leaving && loader.item && loader.item.onBack && loader.item.onBack(event.x, event.y)) app.back() }
            }
        }
    }
    function _gone() {
        for (let i = pages.count - 1; i > 0; i--)
            if (pages.get(i).leaving && stack.itemAt(i).off >= 1) pages.remove(i)
        app._settle()
    }

    // The middle of the thing a screen reader calls `name` on the page in
    // front, or null: how a test finds what to touch.
    function where(name) {
        const page = stack.itemAt(app.topIndex)
        function look(it) {
            if (!it.visible || it.width <= 0) return null
            if (it.Accessible.name === name) return it
            for (const kid of it.children) { const f = look(kid); if (f) return f }
            return null
        }
        const f = page ? look(page) : null
        if (!f) return null
        const p = f.mapToItem(app, f.width / 2, f.height / 2)
        return { x: p.x, y: p.y, width: f.width, height: f.height, on: f.enabled }
    }
}
