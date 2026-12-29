import QtQuick
import "../kit"
import "../../"
import "../../mobile"
import "format.js" as Format

// Rime Computers: a phone's way to the computers it is paired with.
FocusScope {
    id: app

    readonly property ThemeSet theme: Phone.theme
    // Whether a person is looking at the app.
    property bool inFront: true
    onInFrontChanged: Link.ask("visible", { on: app.inFront })

    readonly property string gate: Link.vault === "starting" ? "" : Link.vault === "open" ? "ListPage" : "LockPage"
    onGateChanged: app._home()
    Component.onCompleted: { app._home(); Link.ask("visible", { on: app.inFront }) }
    // Waits for the helper's own word, so nobody sees a lock flash past.
    function _home() {
        stack.reset(app.gate)
        if (app.gate === "ListPage") stack.rest()
    }

    PageStack {
        id: stack
        anchors.fill: parent
        focus: true
        folder: "../computers/pages"
        owner: app
        appId: "org.rimeos.Computers"
        inFront: app.inFront
    }
    function go(name, args) { stack.go(name, args) }
    function back() { return stack.back() }
    function home() { stack.home() }
    function swap(name, args) { stack.swap(name, args) }
    function where(name) { return stack.where(name) }

    // For the test and for a person asking: where the app is.
    function status() {
        const f = app.Window.activeFocusItem
        return { typing: f !== null && f.inputMethodHints !== undefined, focus: String(f), vault: Link.vault, pages: stack.names(), sent: Object.values(Link.sent).reduce((n, l) => n + l.length, 0), moving: stack.moving(), front: app.inFront, width: app.width, height: app.height,
                 computers: Link.computers.map(c => ({ name: c.name, phase: c.phase, live: c.live, needs: c.needs })),
                 waiting: Format.waiting(Link.computers, Link.asks).length }
    }
}
