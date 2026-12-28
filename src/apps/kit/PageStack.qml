import QtQuick
import "../../"
import "../../mobile"

// An app's pages, one sliding over the other. Back is a button on every page
// and the shell's side swipe, which arrives as Alt+Left.
FocusScope {
    id: app

    // Where the pages are, and what each is told: its app, for `go` and `back`.
    // The folder is written as seen from here, such as "../store/pages": an
    // address from Qt.resolvedUrl is a different one to the engine, and the
    // pages would get singletons of their own.
    property string folder: ""
    property var owner: null
    // Whether a person is looking at the app.
    property bool inFront: true
    // Back was asked for on the first page.
    signal bottomed()
    // The names of the pages, the one in front last.
    function names() { const out = []; for (let i = 0; i < pages.count; i++) if (!pages.get(i).leaving) out.push(pages.get(i).name); return out }
    function moving() { for (let i = 0; i < stack.count; i++) { const o = stack.itemAt(i); if (o && o.off > 0) return true } return false }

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
    function back() {
        for (let i = pages.count - 1; i > 0; i--)
            if (!pages.get(i).leaving) { app._rest(); pages.setProperty(i, "leaving", true); app._settle(); return true }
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

    Rectangle { anchors.fill: parent; color: PhoneLook.page }

    Repeater {
        id: stack
        model: pages
        delegate: Item {
            id: holder
            required property int index
            required property string name
            required property string args
            required property bool leaving
            readonly property bool front: holder.index === app.topIndex
            width: app.width; height: app.height
            // 0 in place, 1 off to the right.
            property real off: holder.index > 0 ? 1 : 0
            x: Motion.reduced ? 0 : Math.round(holder.off * app.width)
            opacity: Motion.reduced ? 1 - holder.off : 1
            // A covered page is not drawn once the one above has arrived.
            property bool covered: false
            visible: !holder.covered
            Component.onCompleted: { holder.off = 0; if (!holder.front && !holder.leaving) cover.restart() }
            onLeavingChanged: if (leaving) holder.off = 1
            onFrontChanged: { if (holder.front) holder.covered = false; else if (!holder.leaving) cover.restart() }
            Timer { id: cover; interval: Motion.page + 60; onTriggered: if (!holder.front && !holder.leaving) holder.covered = true }
            Behavior on off {
                NumberAnimation {
                    duration: Motion.page; easing.type: Easing.BezierSpline; easing.bezierCurve: Motion.emphasizedDecel
                    onRunningChanged: if (!running && holder.leaving) Qt.callLater(app._gone)
                }
            }
            Rectangle { anchors.fill: parent; color: PhoneLook.page }
            MouseArea { anchors.fill: parent }          // nothing falls through to the page beneath
            Loader {
                id: loader
                anchors.fill: parent
                enabled: holder.front
                Component.onCompleted: setSource(app.folder + "/" + holder.name + ".qml", JSON.parse(holder.args))
                onLoaded: {
                    item.app = app.owner
                    item.shown = Qt.binding(() => holder.front && app.inFront)
                    item.back.connect(app.back)
                }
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
