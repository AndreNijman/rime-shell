import QtQuick
import "../../kit"
import "../"
import "../../../"
import "../../../mobile"
import "../photos.js" as Pics

// The phone's side of Google Photos: whether everything is there, how much room is left, and the way in.
AppPage {
    id: root
    property var app: null
    readonly property var backup: root.app ? root.app.backup : null
    readonly property var state_: root.backup ? root.backup.state : ({})
    readonly property bool linked: root.backup !== null && root.backup.linked
    readonly property var now: Pics.backup(root.state_)
    readonly property var room: root.state_.room || null
    title: "Google Photos"
    backable: false

    Card {
        id: first
        block: true; width: parent.width; visible: !root.linked
        Line { width: parent.width; on: first.inks; size: PhoneLook.text.card; text: "Keep a copy of everything" }
        Line { width: parent.width; on: first.inks; text: "Every picture and film goes to your Google Photos at full size, on Wi-Fi, while the phone charges." }
        Item { width: 1; height: root.theme.px(PhoneLook.tight) }
        PillButton { on: first.inks; strong: true; label: "Connect"; onTapped: root.app.go("ConnectPage") }
    }
    Card {
        id: block
        block: true; width: parent.width; visible: root.linked
        Line { width: parent.width; on: block.inks; size: PhoneLook.text.card; text: root.now.title; Accessible.name: text }
        Line { width: parent.width; on: block.inks; visible: text !== ""; text: root.now.detail; elide: Text.ElideRight; maximumLineCount: 3 }
        Item { width: 1; height: root.theme.px(PhoneLook.tight); visible: bar.visible }
        Rectangle {
            id: bar
            readonly property real part: root.room && root.room.limit > 0 ? Math.min(1, root.room.used / root.room.limit) : 0
            visible: root.room !== null && root.room.limit > 0
            width: parent.width; height: root.theme.px(8); radius: height / 2; color: Qt.alpha(PhoneLook.blockInk, 0.18)
            Rectangle { width: Math.max(height, parent.width * parent.part); height: parent.height; radius: parent.radius; color: PhoneLook.blockInk }
        }
        Line { on: block.inks; quiet: true; size: PhoneLook.text.small; visible: root.room !== null
               text: !root.room ? "" : root.room.limit > 0 ? Pics.size(root.room.limit - root.room.used) + " free of " + Pics.size(root.room.limit) : Pics.size(root.room.used) + " used" }
        Item { width: 1; height: root.theme.px(PhoneLook.tight); visible: root.now.act !== "" }
        PillButton {
            visible: root.now.act !== ""; on: block.inks; strong: root.now.act !== "now"
            label: root.now.act === "now" ? "Back up now" : root.now.act === "connect" ? "Sign in" : "Turn it on"
            onTapped: root.now.act === "now" ? root.backup.now() : root.app.go("ConnectPage")
        }
    }
    Item { width: 1; height: root.theme.px(PhoneLook.gap) }
    Group {
        width: parent.width
        Row2 { width: parent.width; label: "Open Google Photos"; detail: "All your pictures, albums, people and search"; onTapped: root.backup.open("https://photos.google.com/") }
        Row2 { width: parent.width; visible: root.linked; label: root.backup && root.backup.fetching ? "Choose them in Google Photos" : "Bring pictures here"; opens: false
               detail: root.backup && root.backup.fetching ? "Tap to stop" : "To edit in Darkroom, or to have offline"
               onTapped: if (root.backup.fetching) root.backup.stop(); else root.backup.fetch() }
    }
    Section { width: parent.width; visible: root.linked; text: "Backup" }
    Group {
        width: parent.width; visible: root.linked
        SwitchRow { width: parent.width; label: "Back up"; on: root.backup ? root.backup.settings.on : false; onTapped: root.backup.set("on", !on) }
        SwitchRow { width: parent.width; label: "On battery too"; on: root.backup ? root.backup.settings.anytime : false; onTapped: root.backup.set("anytime", !on) }
        SwitchRow { width: parent.width; label: "On mobile data too"; on: root.backup ? root.backup.settings.mobileData : false; onTapped: root.backup.set("mobileData", !on) }
        Row2 { width: parent.width; label: "Folders"; onTapped: root.app.go("WhichPage") }
    }
    Note {
        width: parent.width; topPadding: root.theme.px(PhoneLook.edge); visible: root.linked
        readonly property int drive: root.state_.sent ? root.state_.sent.drive || 0 : 0
        readonly property int no: root.state_.refused || 0
        text: "Darkroom's pictures aren't sent." + (drive > 0 ? " " + Pics.many(drive, "file", "files") + " Google Photos doesn't take " + (drive === 1 ? "is" : "are") + " in Google Drive, under Rime Photos." : "") + (no > 0 ? " Google took " + Pics.many(no, "file", "files") + " neither way." : "")
    }
    Item { width: 1; height: root.theme.px(PhoneLook.section); visible: root.linked }
    PillButton { visible: root.linked; small: true; outlined: true; label: "Disconnect"; onTapped: sure.open = true }

    bar: Item { width: 1; height: 1 }

    AskSheet {
        id: sure
        parent: root
        Line { width: parent.width; size: PhoneLook.text.card; text: "Disconnect Google Photos?" }
        Line { width: parent.width; text: "Nothing more is sent. What is there stays there, and what is on the phone stays on the phone." }
        PillButton { width: parent.width; label: "Disconnect"; name: "Yes, disconnect"; onTapped: { sure.open = false; root.backup.disconnect() } }
        PillButton { width: parent.width; outlined: true; label: "Stay connected"; onTapped: sure.open = false }
    }
}
