import QtQuick
import "../../"
import "../../mobile"

// The pages of an app's tabs, one of them in view. To change, the old one steps
// aside and out, and the new one comes in from where its tab is.
Item {
    id: root
    default property alias pages: holder.data
    property int current: 0
    property int _was: 0
    readonly property bool moving: change.running
    Item { id: holder; anchors.fill: parent }
    function _page(i) { return holder.children[i] || null }
    function _still() { for (let i = 0; i < holder.children.length; i++) { const p = root._page(i); p.visible = i === root.current; p.opacity = 1; p.x = 0 } }
    Component.onCompleted: { root._was = root.current; root._still() }
    onCurrentChanged: {
        change.complete()
        const old = root._page(root._was), next = root._page(root.current), way = root.current > root._was ? 1 : -1
        root._was = root.current
        if (Motion.reduced || !old || !next || !root.visible) return root._still()
        out.target = away.target = old; come.target = show.target = next
        away.to = -way * Phone.theme.px(44); come.from = way * Phone.theme.px(72)
        next.opacity = 0; next.x = come.from; next.visible = true
        change.restart()
    }
    ParallelAnimation {
        id: change
        onFinished: root._still()
        Soft { id: away; property: "x"; duration: Motion.softPageOut }
        NumberAnimation { id: out; property: "opacity"; to: 0; duration: Motion.softPageOut }
        SequentialAnimation {
            PauseAnimation { duration: Motion.softPageWait }
            ParallelAnimation {
                Soft { id: come; property: "x"; to: 0; duration: Motion.softPage }
                Soft { id: show; property: "opacity"; to: 1; duration: Motion.softPage }
            }
        }
    }
}
