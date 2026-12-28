import QtQuick

// One line that ends at a word: `full` as far as there is room for it.
Line {
    id: root
    property string full: ""
    wrapMode: Text.NoWrap
    text: {
        if (metrics.advanceWidth(root.full) <= root.width) return root.full
        const words = root.full.split(" ")
        while (words.length > 1) {
            words.pop()
            const less = words.join(" ").replace(/[\s,.;:\-–—(]+$/, "") + "…"
            if (metrics.advanceWidth(less) <= root.width) return less
        }
        return root.full
    }
    elide: Text.ElideRight              // one word wider than the line
    FontMetrics { id: metrics; font: root.font }
}
