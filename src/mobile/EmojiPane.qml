import QtQuick
import Quickshell
import Quickshell.Io
import "../"

// The emoji, in place of the keys and as high as they are. The last used come
// first; a sign at the bottom goes to its kind.
Item {
    id: root
    readonly property ThemeSet theme: Phone.theme
    signal typed(string text)
    signal erase()
    signal letters()
    property var kinds: []              // a list of emoji each
    readonly property int columns: 8
    property var _first: []             // the row each kind starts at
    FileView {
        path: Quickshell.shellDir + "/src/mobile/words/emoji.txt"
        onLoaded: root.kinds = text().trim().split("\n").map(l => l.split(" "))
    }
    // Set as it opens, not while it is used: what was tapped would move away.
    property var last: []
    Component.onCompleted: root.last = Suggest.recent.slice(0, 2 * root.columns)

    readonly property var cells: {
        const out = [], first = []
        for (const kind of root.last.length > 0 ? [root.last].concat(root.kinds) : root.kinds) {
            first.push(out.length / root.columns)
            for (const e of kind) out.push(e)
            while (out.length % root.columns !== 0) out.push("")
        }
        root._first = root.last.length > 0 ? first.slice(1) : first
        return out
    }
    GridView {
        id: grid
        anchors { left: parent.left; right: parent.right; top: parent.top; bottom: row.top }
        clip: true; reuseItems: true
        cellWidth: Math.floor(width / root.columns); cellHeight: root.theme.px(46)
        model: root.cells
        delegate: TouchButton {
            required property string modelData
            width: grid.cellWidth; height: grid.cellHeight; radius: root.theme.px(PhoneLook.corner.key)
            enabled: modelData !== ""; opacity: 1; name: modelData
            Accessible.ignored: modelData === ""
            onTapped: { Haptics.play("key"); root.typed(modelData) }
            Text { anchors.centerIn: parent; text: parent.modelData; font.family: "Noto Color Emoji"; color: PhoneLook.ink; font.pixelSize: root.theme.fs(27); renderType: Text.NativeRendering }
        }
    }
    Row {
        id: row
        anchors { left: parent.left; right: parent.right; bottom: parent.bottom; bottomMargin: root.theme.px(8) }
        height: root.theme.px(52)
        readonly property real side: width * 0.15       // as wide as the keys they stand for
        TouchButton {
            width: row.side; height: parent.height; name: "Letters"; onTapped: root.letters()
            Rectangle { anchors { fill: parent; margins: root.theme.px(4); leftMargin: root.theme.px(2.5); rightMargin: root.theme.px(2.5) }
                        radius: root.theme.px(PhoneLook.corner.key); color: PhoneLook.keyOther
                        Text { anchors.centerIn: parent; text: "ABC"; color: PhoneLook.ink; font.family: PhoneLook.font; font.pixelSize: root.theme.fs(PhoneLook.text.small) } }
        }
        Repeater {
            model: root.kinds.length
            TouchButton {
                required property int index
                width: (row.width - 2 * row.side) / Math.max(1, root.kinds.length); height: row.height
                radius: root.theme.px(PhoneLook.corner.key)
                name: root.kinds[index][0]
                onTapped: { Haptics.play("tick"); grid.positionViewAtIndex(root._first[index] * root.columns, GridView.Beginning) }
                Text { anchors.centerIn: parent; text: root.kinds[parent.index][0]; font.family: "Noto Color Emoji"; color: PhoneLook.ink; font.pixelSize: root.theme.fs(18); renderType: Text.NativeRendering
                       opacity: Math.round(grid.contentY / grid.cellHeight) >= root._first[parent.index] && !(Math.round(grid.contentY / grid.cellHeight) >= (root._first[parent.index + 1] ?? Infinity)) ? 1 : 0.5 }
            }
        }
        TouchButton {
            width: row.side; height: parent.height; name: "Backspace"; onTapped: { Haptics.play("key"); root.erase() }
            Rectangle { anchors { fill: parent; margins: root.theme.px(4); leftMargin: root.theme.px(2.5); rightMargin: root.theme.px(2.5) }
                        radius: root.theme.px(PhoneLook.corner.key); color: PhoneLook.keyOther
                        Text { anchors.centerIn: parent; text: "󰁮"; color: PhoneLook.ink; font.family: Theme.fontIcon; font.pixelSize: root.theme.fs(PhoneLook.text.card) } }
        }
    }
}
