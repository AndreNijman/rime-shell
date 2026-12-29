import QtQuick
import "../../"
import "../../mobile"
import "../kit"
import "photos.js" as Pics

// What a Library holds, day by day, each picture in its own shape. Only the lines on the screen exist.
ListView {
    id: root
    property var library: null
    property var app: null
    property real spare: 0
    readonly property real side: Phone.theme.px(PhoneLook.edge)
    readonly property bool handled: grip.drag.active
    model: root.library
    clip: true
    reuseItems: true
    cacheBuffer: Phone.theme.px(300)
    boundsBehavior: Flickable.StopAtBounds
    bottomMargin: root.spare + Phone.theme.px(PhoneLook.pad)
    // What is new comes in where it belongs, and the page stays where it was.
    property real _at: 0
    Connections {
        target: root.library
        function onModelAboutToBeReset() { root._at = root.contentY - root.originY }
        function onModelReset() { root.forceLayout(); if (root._at > 0) root.contentY = Math.min(root.originY + root._at, Math.max(root.originY, root.contentHeight + root.originY + root.bottomMargin - root.height)) }
    }
    // Not quite at the top looks like a fault: the page's name is cut by what it scrolls under.
    function _flush() { if (root.contentY - root.originY < 1) root.contentY = root.originY }
    onMovementEnded: root._flush()
    // Where the picture `i` stands now, in the page's own units, or null while it is off the screen.
    function place(i) {
        for (const line of root.contentItem.children) {
            if (line.tileOf === undefined || !line.visible) continue
            const t = line.tileOf(i)
            if (t) { const p = t.mapToItem(root, 0, 0); return p.y + t.height > 0 && p.y < root.height ? { x: p.x, y: p.y, width: t.width, height: t.height } : null }
        }
        return null
    }
    function bring(i) { if (root.place(i)) return; root.positionViewAtIndex(root.library.rowOf(i), ListView.Contain); root.forceLayout() }

    delegate: Item {
        id: line
        required property string title
        required property var tiles
        required property real tall
        required property int index
        width: root.width; height: line.tall
        function tileOf(i) { for (let k = 0; k < many.count; k++) { const t = many.itemAt(k); if (t && t.modelData.i === i) return t } return null }
        Line {
            visible: line.title !== ""
            anchors { left: parent.left; leftMargin: Phone.theme.px(PhoneLook.inset); bottom: parent.bottom; bottomMargin: Phone.theme.px(12) }
            text: line.title; size: PhoneLook.text.heading; Accessible.role: Accessible.Heading; Accessible.name: text
        }
        Repeater {
            id: many
            model: line.tiles
            Tile {
                id: tile
                required property var modelData
                one: modelData
                x: root.side + modelData.x; width: modelData.w; height: line.tall - root.library.gap
                choosing: root.app.choosing; chosen: root.app.chosen[modelData.path] === true
                away: root.app.viewer.covers === modelData.i && root.app.viewer.library === root.library
                onTapped: if (root.app.choosing) root.app.choose(modelData.path, root.library); else root.app.look(root, modelData.i)
                onHeld: root.app.choose(modelData.path, root.library)
            }
        }
    }

    // A long page is gone through by its side: the month stands beside the finger.
    Item {
        id: grip
        parent: root
        readonly property bool useful: root.contentHeight > 4 * root.height
        readonly property real room: root.height - root.spare - Phone.theme.px(70) - height
        readonly property alias drag: pull
        readonly property real most: Math.max(1, root.contentHeight + root.bottomMargin - root.height)
        anchors.right: parent.right
        width: Phone.theme.px(48); height: Phone.theme.px(56)
        y: Phone.theme.px(70) + grip.room * Math.max(0, Math.min(1, (root.contentY - root.originY) / grip.most))
        opacity: grip.useful && (root.moving || pull.active || linger.running) ? 1 : 0
        visible: opacity > 0
        Behavior on opacity { NumberAnimation { duration: Motion.fadeOut } }
        Timer { id: linger; interval: 900 }
        Connections { target: root; function onMovingChanged() { if (!root.moving) linger.restart() } }
        Rectangle { anchors { right: parent.right; rightMargin: Phone.theme.px(4); verticalCenter: parent.verticalCenter } width: Phone.theme.px(5); height: Phone.theme.px(44); radius: width / 2; color: PhoneLook.pageInk }
        Rectangle {
            visible: pull.active
            anchors { right: parent.left; verticalCenter: parent.verticalCenter }
            width: month.width + 2 * Phone.theme.px(PhoneLook.pad); height: Phone.theme.px(48); radius: height / 2; color: PhoneLook.lit
            Line { id: month; anchors.centerIn: parent; color: PhoneLook.litInk; wrapMode: Text.NoWrap; text: pull.active ? root.library.monthAt(Math.max(0, root.indexAt(root.width / 2, root.contentY + Phone.theme.px(120)))) : "" }
        }
        DragHandler {
            id: pull
            target: null; xAxis.enabled: false; enabled: grip.useful
            property real from: 0
            onActiveChanged: { if (active) from = grip.y; else linger.restart() }
            onActiveTranslationChanged: if (active) root.contentY = root.originY + grip.most * Math.max(0, Math.min(1, (from + activeTranslation.y - Phone.theme.px(70)) / grip.room))
        }
    }
}
