import QtQuick
import "../kit"
import "../../"
import "../../mobile"

// Rime Apps: finding, installing, updating and removing the phone's apps.
FocusScope {
    id: app

    property bool inFront: true
    property int tab: 0                 // Find, or Yours
    Component.onCompleted: stack.reset("TabsPage")

    PageStack {
        id: stack
        anchors.fill: parent
        focus: true
        folder: "../store/pages"
        owner: app
        appId: "org.rimeos.Apps"
        inFront: app.inFront
        onBottomed: app.bottomed()
    }
    function go(name, args) { stack.go(name, args) }
    function back() { return stack.back() }
    function rest() { stack.rest() }
    function where(name) { return stack.where(name) }
    // Back was asked for on the first page, which knows what there is to leave.
    signal bottomed()
    // From outside: an app's own page, or the search with something typed.
    signal searched(string text)
    function show(kind, id) { stack.go("AppInfoPage", { card: { kind: kind, id: id, name: "", summary: "", icon: "", fit: "", "with": "" } }) }
    // An app file that was opened: what it is, and whether to install it.
    function file(path) { stack.home(); stack.go("FilePage", { path: path }) }
    function search(text) { stack.home(); app.tab = 0; app.searched(text) }

    // For the test and for a person asking: where the app is.
    function status() {
        const f = app.Window.activeFocusItem
        return { typing: f !== null && f.inputMethodHints !== undefined, pages: stack.names().map(n => n === "TabsPage" ? ["HomePage", "YoursPage"][app.tab] : n), moving: stack.moving(), front: app.inFront,
                 width: app.width, height: app.height, gone: Store.gone, state: Store.state }
    }
}
