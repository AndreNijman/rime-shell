import QtQuick
import Quickshell
import Quickshell.Io
import "../kit"
import "../../"
import "../../mobile"
import "photos.js" as Pics

// What is asked and said about one picture or several: how to share, whether to delete, what it is.
Item {
    id: root
    readonly property ThemeSet theme: Phone.theme
    property var app: null
    property var backup: null
    property string which: ""           // "share", "bin", "about"
    property var ones: []
    property var where: []              // what the backup knows of each
    readonly property bool open: root.which !== ""
    readonly property bool moving: settle.running
    onWhichChanged: settle.restart()
    Timer { id: settle; interval: Motion.fadeIn + 30 }
    signal said(string words)
    signal gone(var paths)

    function ask(what, ones) {
        if (ones.length === 0) return
        root.ones = ones; root.where = []
        // What deleting means is known before it is asked.
        if (what === "share") { root.which = what; return }
        root.backup.about(ones.map(o => o.path), found => { root.where = found; root.which = what })
    }
    readonly property var one: root.ones[0] || ({ path: "", width: 0, height: 0, bytes: 0, time: 0 })
    readonly property var place: root.where[0] || ({ state: "", link: "" })
    readonly property string link: root.ones.length === 1 ? root.place.link || "" : ""
    function _files() { return root.ones.map(o => o.path) }
    function _run(command, words) { does.words = words; does.command = command; does.running = true; root.which = "" }
    Process { id: does; property string words: ""; onExited: code => root.said(code === 0 ? does.words : "That didn't work.") }

    component Sheet: AskSheet {
        property string name
        open: root.which === name
        onOpenChanged: if (!open && root.which === name) { root.which = ""; open = Qt.binding(() => root.which === name) }
    }

    Sheet {
        id: share
        name: "share"
        Line { width: parent.width; size: PhoneLook.text.card; text: root.ones.length === 1 ? "Share it" : "Share " + root.ones.length + " pictures" }
        Group {
            width: parent.width
            Row2 { width: parent.width; glyph: "copy"; opens: false; label: "Copy"; detail: "To paste in a message"
                   onTapped: root._run(["sh", "-c", 'printf "%s\\r\\n" "$@" | wl-copy --type text/uri-list', "copy"].concat(root._files().map(Pics.uri)), "Copied") }
            Row2 { width: parent.width; glyph: "laptop"; opens: false; label: "Send nearby"; detail: "To a phone or computer on this Wi-Fi, with LocalSend"
                   onTapped: { root.which = ""; Quickshell.execDetached(["localsend_app"].concat(root._files())) } }
            Row2 { width: parent.width; glyph: "mail"; opens: false; label: "Mail"
                   onTapped: { root.which = ""; const a = ["xdg-email"]; for (const f of root._files()) a.push("--attach", f); Quickshell.execDetached(a) } }
        }
    }

    Sheet {
        id: bin
        name: "bin"
        readonly property var says: Pics.gone(root.where, root.ones.length, new Date())
        Line { width: parent.width; size: PhoneLook.text.card; text: bin.says.title }
        Line { width: parent.width; text: bin.says.detail }
        Note { width: parent.width; visible: root.link !== ""; text: "To be rid of it everywhere, delete it in Google Photos too." }
        Item { width: 1; height: root.theme.px(PhoneLook.tight) }
        PillButton { width: parent.width; strong: bin.says.safe; label: "Delete from the phone"; danger: !bin.says.safe
                     onTapped: { const f = [].concat(...root.ones.map(o => o.raw ? [o.path, o.raw] : [o.path])); trash.paths = root._files(); trash.command = ["gio", "trash", "--"].concat(f); trash.running = true; root.which = "" } }
        PillButton { width: parent.width; visible: root.link !== ""; label: "Open it in Google Photos"; onTapped: { root.which = ""; root.backup.open(root.link) } }
        PillButton { width: parent.width; outlined: true; label: "Keep"; onTapped: root.which = "" }
    }
    Process {
        id: trash
        property var paths: []
        onExited: code => { if (code === 0) { root.gone(trash.paths); root.said(trash.paths.length === 1 ? "It is in the phone's bin" : trash.paths.length + " are in the phone's bin") } else root.said("The phone couldn't delete it.") }
    }

    Sheet {
        id: about
        name: "about"
        readonly property string took: root.one.time ? Pics.day(root.one.time, new Date()) + ", " + Pics.clock(root.one.time, root.app.h24) : ""
        readonly property string facts: [root.one.seconds > 0 ? Pics.length(root.one.seconds) : "", root.one.width > 0 ? root.one.width + " by " + root.one.height : "", root.one.bytes > 0 ? Pics.size(root.one.bytes) : ""].filter(w => w).join(", ")
        Line { width: parent.width; size: PhoneLook.text.card; visible: text !== ""; text: about.took; Accessible.name: text }
        Line { width: parent.width; text: Pics.name(root.one.path); wrapMode: Text.WrapAnywhere }
        Line { width: parent.width; quiet: true; size: PhoneLook.text.small; text: about.facts + (root.one.raw ? ", with its raw" : "") + (about.facts === "" ? "In " : "\nIn ") + Pics.folder(root.one.path) }
        Item { width: 1; height: root.theme.px(PhoneLook.tight) }
        Row {
            spacing: root.theme.px(PhoneLook.gap)
            Symbol { glyph: root.place.state === "photos" || root.place.state === "drive" ? "check" : "cloud"; color: PhoneLook.pageInk }
            Line { text: Pics.where(root.place.state); anchors.verticalCenter: parent.verticalCenter }
        }
        PillButton { width: parent.width; visible: root.link !== ""; label: root.place.state === "drive" ? "Open it in Google Drive" : "Open it in Google Photos"; onTapped: { root.which = ""; root.backup.open(root.link) } }
    }
}
