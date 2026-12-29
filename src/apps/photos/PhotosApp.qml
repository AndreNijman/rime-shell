import QtQuick
import Quickshell
import Quickshell.Io
import Rime.Photos
import "../kit"
import "../../"
import "../../mobile"
import "../../services"
import "photos.js" as Pics

// Rime Photos: the pictures and films on the phone, and what goes from it to Google Photos.
FocusScope {
    id: app
    property bool inFront: true
    property int tab: 0                 // Photos, Folders, Google
    readonly property bool h24: SettingsService.clockFormat === "24" || SettingsService.clockFormat !== "12" && !/a/i.test(Qt.locale().timeFormat(Locale.ShortFormat))
    readonly property alias viewer: viewer
    readonly property alias backup: backup
    readonly property alias library: library

    // Everything on the phone, or what was searched for.
    Library { id: library; watching: app.inFront; gap: Phone.theme.px(4); line: Phone.theme.px(136); head: Phone.theme.px(58); width: app.width - 2 * Phone.theme.px(PhoneLook.edge) }
    Backup {
        id: backup
        shown: app.inFront
        onTold: words => note.say(words)
        // One that was fetched is wanted at once; of several, the page has them.
        onGot: (path, of) => { app._came = of === 1 ? path : ""; if (of > 1) app.tab = 0; library.look(); app._show() }
    }
    property string _came: ""
    function _show() { const i = app._came === "" ? -1 : library.indexOf(app._came); if (i < 0) return; app._came = ""; stack.home(); app.tab = 0; Qt.callLater(() => app.shows(i)) }
    Connections { target: library; function onChanged() { app._show(); app._openFile() } }
    signal shows(int i)                 // the page of photos has the place for it

    // One picture that was opened from elsewhere. It may be in none of the folders that are looked through.
    property string _file: Quickshell.env("RIME_PHOTOS_FILE") || ""
    function open(path) { app._file = path; app._openFile() }
    function _openFile() {
        if (app._file === "" || !library.ready) return
        const path = decodeURIComponent(app._file.replace(/^file:\/\//, "")), i = library.indexOf(path)
        app._file = ""
        sheets.which = ""; app.chosen = ({})
        if (i >= 0) { app._came = path; return app._show() }
        lone.path = path
        viewer.look({ library: lone, place: () => null, bring: () => { } }, 0)
    }
    QtObject {
        id: lone
        property string path: ""
        readonly property int count: lone.path === "" ? 0 : 1
        signal changed()
        function at(i) { return { path: lone.path, raw: "", time: 0, bytes: 0, changed: 0, width: 0, height: 0, seconds: 0, film: false, isRaw: false } }
        function indexOf(path) { return path === lone.path ? 0 : -1 }
        function forget(paths) { if (paths.includes(lone.path)) { lone.path = ""; lone.changed() } }
    }

    Component.onCompleted: stack.reset("TabsPage")
    PageStack {
        id: stack
        anchors.fill: parent
        focus: true
        folder: "../photos/pages"
        owner: app
        inFront: app.inFront
        under: app.over
        onBottomed: app.bottomed()
    }
    function go(name, args) { stack.go(name, args) }
    function rest() { stack.rest() }
    signal bottomed()

    // ── what is over the pages ──────────────────────────────────────────────
    readonly property bool over: viewer.open || app.choosing || sheets.open
    function back() {
        if (sheets.open) sheets.which = ""
        else if (viewer.open) viewer.close()
        else if (app.choosing) app.chosen = ({})
        else stack.back()
    }
    Shortcut { sequences: ["Alt+Left", "Back"]; context: Qt.ApplicationShortcut; enabled: app.over; onActivated: app.back() }

    property var chosen: ({})           // paths
    readonly property int many: Object.keys(app.chosen).length
    readonly property bool choosing: app.many > 0
    property var _of: null          // whose they are
    function choose(path, library) { const c = Object.assign({}, app.chosen); if (c[path]) delete c[path]; else c[path] = true; app._of = library; app.chosen = c }
    function look(grid, i) { app.rest(); viewer.look(grid, i) }

    Viewer { id: viewer; anchors.fill: parent; app: app }

    // What was chosen, and what to do with it.
    Rectangle {
        id: tray
        x: Phone.theme.px(PhoneLook.edge); width: parent.width - 2 * x; height: Phone.theme.px(72); radius: height / 2; color: PhoneLook.nav
        anchors { bottom: parent.bottom; bottomMargin: Phone.theme.px(PhoneLook.tight) }
        visible: opacity > 0; opacity: app.choosing ? 1 : 0; enabled: app.choosing
        Behavior on opacity { NumberAnimation { duration: Motion.fadeOut } }
        MouseArea { anchors.fill: parent }
        PillButton { id: none; x: Phone.theme.px(8); y: x; width: height; height: Phone.theme.px(56); fill: "transparent"; ink: PhoneLook.navInk; glyph: "x"; name: "Choose none"; onTapped: app.chosen = ({}) }
        Line { property int n: 1; anchors { left: none.right; verticalCenter: parent.verticalCenter } color: PhoneLook.navInk; text: n + " chosen"
               Connections { target: app; function onManyChanged() { if (app.many > 0) parent.n = app.many } } }
        Row {
            anchors { right: parent.right; rightMargin: Phone.theme.px(8); verticalCenter: parent.verticalCenter }
            Repeater {
                model: [["share", "Share"], ["bin", "Delete"]]
                PillButton { required property var modelData; width: Phone.theme.px(64); height: Phone.theme.px(56); fill: "transparent"; ink: PhoneLook.navInk; glyph: modelData[0]; name: modelData[1] + " what is chosen"
                             onTapped: app.act(modelData[0], app._picked()) }
            }
        }
    }
    function _picked() { return Object.keys(app.chosen).map(p => app._of.at(app._of.indexOf(p))).filter(o => o.path) }

    // ── what is done with them ──────────────────────────────────────────────
    function act(what, ones) {
        if (what !== "sliders") return sheets.ask(what, ones)
        const by = Quickshell.env("RIME_PHOTOS_EDIT") || "rime-darkroom-app"
        // The raw has more to work with.
        Quickshell.execDetached([by, ones[0].raw || ones[0].path])
    }
    Sheets {
        id: sheets
        anchors.fill: parent
        app: app; backup: backup
        onSaid: words => note.say(words)
        onGone: paths => {
            // The page it was on, and the page of everything.
            for (const l of [library, viewer.library, app._of]) if (l) l.forget(paths)
            app.chosen = ({})
            backup.count()
        }
    }

    // What came of something, where no page says it.
    Rectangle {
        id: note
        function say(text) { words.text = text; note.opacity = 1; hide.interval = 2500 + text.length * 45; hide.restart() }
        x: Phone.theme.px(PhoneLook.edge); y: Phone.theme.px(PhoneLook.tight); width: parent.width - 2 * x
        height: words.height + 2 * Phone.theme.px(PhoneLook.pad); radius: Phone.theme.px(PhoneLook.corner.note); color: PhoneLook.pageHigh
        visible: opacity > 0; opacity: 0
        Behavior on opacity { NumberAnimation { duration: Motion.fadeIn } }
        Line { id: words; x: Phone.theme.px(PhoneLook.pad); y: x; width: parent.width - 2 * x }
        Timer { id: hide; onTriggered: note.opacity = 0 }
        MouseArea { anchors.fill: parent; onClicked: note.opacity = 0 }
        Accessible.role: Accessible.AlertMessage; Accessible.name: words.text
    }

    // For the test, and for a person asking.
    function status() {
        return { pages: stack.names().map(n => n === "TabsPage" ? ["PhotosPage", "FoldersPage", "GooglePage"][app.tab] : n), moving: stack.moving() || viewer.moving || sheets.moving, ready: library.ready, count: library.count, total: library.total,
                 viewer: viewer.open ? viewer.one?.path ?? "" : "", chosen: app.many, sheet: sheets.which, linked: backup.linked, backup: backup.state, said: note.opacity > 0 ? words.text : "", front: app.inFront }
    }
}
