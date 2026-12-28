import QtQuick
import "../"
import "../services"
import "../apps/store/words.js" as StoreWords

// What else an app can do: its own actions, its place on the home screen,
// closing it, and its page in Rime Apps when it came from there.
Column {
    id: root
    readonly property var entry: MobileState.sheetApp
    readonly property var running: root.entry ? MobileState.runningFor(root.entry) : null
    readonly property bool pinned: root.entry !== null && HomeLayout.has(root.entry.id)
    spacing: Phone.theme.px(4)
    SheetTitle { tones: PhoneLook.panel; width: parent.width; text: root.entry ? root.entry.name : "" }
    Repeater {
        model: root.entry ? root.entry.actions.slice(0, 5) : []
        SheetRow {
            tones: PhoneLook.panel
            required property var modelData
            width: root.width; glyph: "󰅂"; label: modelData.name
            onTapped: { MobileState.closeSheet(); modelData.execute() }
        }
    }
    SheetRow {
        tones: PhoneLook.panel
        width: parent.width
        glyph: root.pinned ? "󰐄" : "󰐃"
        label: root.pinned ? "Remove from home screen" : "Add to home screen"
        onTapped: { if (root.pinned) HomeLayout.remove(root.entry.id); else HomeLayout.add(root.entry.id); MobileState.closeSheet() }
    }
    SheetRow {
        tones: PhoneLook.panel
        readonly property var got: root.entry && MobileState.store ? StoreWords.removable(root.entry.id, root.entry.command) : null
        width: parent.width; visible: got !== null
        glyph: "󰏔"; label: "Update or remove"
        onTapped: MobileState.openStore(["show", got.kind, got.id])
    }
    SheetRow {
        tones: PhoneLook.panel
        width: parent.width; visible: root.running !== null
        glyph: "󰅖"; label: "Close"
        onTapped: { root.running.close(); MobileState.closeSheet() }
    }
}
