import QtQuick
import "../../"
import "../../mobile"

// A session's screen, drawn from what the helper says changed: rows of runs,
// each at its column. One row changing redraws that row.
Item {
    id: root
    property real size: 13
    // Dark by day as well: the sixteen colours a program picks from come from
    // the computer, and they are made for a dark ground.
    readonly property color ground: PhoneLook.dark ? PhoneLook.page : Theme.fixedDark
    readonly property color ink: PhoneLook.dark ? PhoneLook.pageInk : Theme.fixedLight
    readonly property real cellWidth: hundred.advanceWidth / 100
    readonly property real cellHeight: Math.ceil(metrics.height)
    readonly property int cols: Math.max(20, Math.floor(root.width / root.cellWidth))
    readonly property int rows: Math.max(4, Math.floor(root.height / root.cellHeight))
    property var frame: ({ phase: "opening", back: 0, history: 0, cursor: false, row: 0, col: 0, message: "", rows: 0 })
    property int shownRows: 0

    TextMetrics { id: hundred; font: metrics.font; text: "0".repeat(100) }
    FontMetrics { id: metrics; font.family: Theme.fontMono; font.pixelSize: Math.max(6, root.size * Phone.theme.scale); font.hintingPreference: Font.PreferNoHinting }

    ListModel { id: lines }
    Connections {
        target: Link
        function onTerm(f) {
            root.shownRows = f.rows
            while (lines.count > f.rows) lines.remove(lines.count - 1)
            while (lines.count < f.rows) lines.append({ runs: "[]" })
            for (const r in f.lines) lines.setProperty(Number(r), "runs", JSON.stringify(f.lines[r]))
            root.frame = f
        }
    }
    clip: true
    Repeater {
        model: lines
        delegate: Item {
            id: line
            required property int index
            required property string runs
            y: index * root.cellHeight; width: root.width; height: root.cellHeight
            Repeater {
                model: JSON.parse(line.runs)
                // column, columns wide, text, ink, ground, attributes
                delegate: Item {
                    id: run
                    required property var modelData
                    readonly property int attrs: modelData[5]
                    x: modelData[0] * root.cellWidth
                    width: modelData[1] * root.cellWidth; height: root.cellHeight
                    Rectangle { anchors.fill: parent; visible: run.modelData[4] !== ""; color: run.modelData[4] || "transparent"; antialiasing: false }
                    Text {
                        text: run.modelData[2]; textFormat: Text.PlainText
                        height: parent.height; verticalAlignment: Text.AlignVCenter
                        color: run.modelData[3] || root.ink
                        font.family: metrics.font.family; font.pixelSize: metrics.font.pixelSize; font.hintingPreference: Font.PreferNoHinting
                        font.bold: (run.attrs & 1) !== 0; font.italic: (run.attrs & 4) !== 0
                        font.underline: (run.attrs & 8) !== 0; font.strikeout: (run.attrs & 128) !== 0
                    }
                }
            }
        }
    }
    Rectangle {
        visible: root.frame.cursor === true
        x: root.frame.col * root.cellWidth; y: root.frame.row * root.cellHeight
        width: root.cellWidth; height: root.cellHeight; radius: 1; color: PhoneLook.dark ? PhoneLook.appAccent : root.ink; opacity: 0.6
    }
}
