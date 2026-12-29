import QtQuick
import "../"
import "../../apps/kit"
import "pages.js" as Pages

// One page of pages.js, with its way back.
AppPage {
    id: root
    property string showing: ""
    title: page.item?.title ?? Pages.page(root.showing)?.title ?? ""
    Loader {
        id: page
        width: parent.width
        source: Pages.page(root.showing)?.file ?? ""
        onLoaded: root.view.contentY = 0
    }
    // A field that takes the keyboard is brought above it.
    Connections { target: root.view; function onHeightChanged() { Qt.callLater(root.follow) } }
    function follow() {
        const f = root.Window.activeFocusItem, v = root.view
        if (!f || !f.cursorRectangle || root.showing === "") return
        const y = f.mapToItem(v.contentItem, 0, f.height + root.theme.px(72)).y
        if (y > v.contentY + root.seen) v.contentY = Math.max(0, Math.min(v.contentHeight - v.height, y - root.seen))
    }
}
