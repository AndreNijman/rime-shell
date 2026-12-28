import QtQuick

// Cards in as many columns as there is room for, each put where there is least above it.
Item {
    id: root
    property int columns: 1
    property real gap: 0
    property bool flat: false
    function settle() { Qt.callLater(root.place) }
    function place() {
        const each = (root.width - (root.columns - 1) * root.gap) / root.columns
        const ends = Array(root.columns).fill(0)
        let last = null
        for (const card of root.children) {
            if (!(card instanceof Card) || !card.visible) continue
            const column = ends.indexOf(Math.min(...ends))
            card.width = each
            card.x = column * (each + root.gap)
            card.y = ends[column]
            ends[column] += card.height + root.gap
            card.last = true
            if (last) last.last = false
            last = card
        }
        root.height = Math.max(0, Math.max(...ends) - root.gap)
    }
    onWidthChanged: root.settle()
    onColumnsChanged: root.settle()
    onChildrenChanged: root.settle()
}
