import QtQuick
import Quickshell
import Quickshell.Widgets
import "../"
import "../../"
import "../../components/controls"
import "../../services"
import "../../services/clipboard.js" as Clipboard

// The clipboard: what is kept first, then what was copied last. The list is one
// Tab stop: Up and Down choose, Enter copies and types it into the window,
// Space or C copies, P keeps it, Delete throws it away.
BarPanel {
    id: root
    panelWidth: Math.min(root.theme.px(480), (root.bar ? root.bar.width : Screen.width) - root.theme.px(40))
    focusItem: list
    onOpened: { root.chosen = root.rows.length > 0 ? root.rows[0].key : ""; list.contentY = list.originY }

    readonly property var pinned:  ClipboardService.pinned  ?? []
    readonly property var entries: ClipboardService.entries ?? []
    // Known by what it says, so that keeping an entry moves its row to the top
    // and does not make another. Two that begin alike are told apart by number.
    readonly property var rows: {
        const seen = {}
        return Clipboard.rows(root.pinned, root.entries).map(r => {
            if (r.isImage) return r
            const n = seen[r.preview] = (seen[r.preview] || 0) + 1
            return Object.assign(r, { key: "t" + n + ":" + r.preview })
        })
    }
    property string chosen: ""
    readonly property int at: root.rows.findIndex(r => r.key === root.chosen)

    function step(dx, dy) {
        if (!list.activeFocus) return list.focusBack(dx, dy)
        if (dx || root.rows.length === 0) return false
        const n = root.rows.length, i = root.at < 0 ? (dy > 0 ? 0 : n - 1) : root.at + dy
        if (i < 0) { if (clear.visible) { clear.forceActiveFocus(Qt.TabFocusReason); return true } return false }
        root.chosen = root.rows[Math.min(n - 1, i)].key
        list.positionViewAtIndex(root.at, ListView.Contain)
        return true
    }
    function copy(row, type) {
        if (row.kind === "pinned") ClipboardService.copyText(row.text || row.preview)
        else ClipboardService.copyEntry(row.id)
        Popups.clipboardOpen = false
        if (type) ClipboardService.typeFromClipboard()
    }
    function keep(row) {
        if (row.isImage) return
        if (row.kind === "pinned") ClipboardService.unpinAt(row.pinIndex)
        else ClipboardService.pinEntry(row.id, row.preview)
    }
    function drop(row) {
        const i = root.rows.findIndex(r => r.key === row.key), after = root.rows[i + 1] || root.rows[i - 1]
        root.chosen = after ? after.key : ""
        if (row.kind === "pinned") {
            ClipboardService.unpinAt(row.pinIndex)
            if (row.storedId !== "") ClipboardService.deleteEntry(row.storedId)
        } else ClipboardService.deleteEntry(row.id)
    }

    PanelHead {
        width: root.contentWidth; text: "Clipboard"
        PanelButton { id: clear; objectName: "clipClear"; visible: root.entries.length > 0; text: "Clear"; label: "Clear everything that is not kept"; onActivated: ClipboardService.wipeHistory() }
    }
    PanelNote {
        visible: root.rows.length === 0
        width: root.contentWidth; big: true
        busy: ClipboardService.loading && root.shown
        text: ClipboardService.loading ? "" : "Copy something to get started"
    }
    ListView {
        id: list
        objectName: "clipList"
        keyNavigationEnabled: false      // the arrows are the panel's, however long the list
        width: root.contentWidth
        height: Math.min(contentHeight, root.theme.px(440), root.maxHeight - root.pad.top - root.pad.bottom - root.theme.px(42))
        visible: root.rows.length > 0
        boundsBehavior: Flickable.StopAtBounds
        interactive: contentHeight > height + 1
        clip: interactive
        spacing: root.theme.px(4)
        activeFocusOnTab: true
        Accessible.role: Accessible.List
        Accessible.name: "Clipboard"
        Accessible.description: root.at >= 0 ? (root.rows[root.at].isImage ? "Picture" : root.rows[root.at].preview) : ""
        // By key, so a row that stays is the same row.
        model: ScriptModel { values: root.rows.map(r => r.key) }
        remove: Transition { NumberAnimation { property: "opacity"; to: 0; duration: Motion.fadeOut } }
        displaced: Transition {
            NumberAnimation { property: "y"; duration: Motion.page; easing.type: Easing.BezierSpline; easing.bezierCurve: Motion.standardDecel }
        }
        move: Transition {
            NumberAnimation { property: "y"; duration: Motion.page; easing.type: Easing.BezierSpline; easing.bezierCurve: Motion.standardDecel }
        }
        function focusBack(dx, dy) {
            if (dy > 0 || dx < 0) { list.forceActiveFocus(Qt.TabFocusReason); if (root.at < 0 && root.rows.length > 0) root.chosen = root.rows[0].key; return true }
            return false
        }
        Keys.onPressed: function (event) {
            InputModality.key(event)
            const row = root.rows[root.at]
            if (!row || event.modifiers & (Qt.ControlModifier | Qt.AltModifier)) return
            event.accepted = true
            switch (event.key) {
            case Qt.Key_Return: case Qt.Key_Enter: root.copy(row, true); break
            case Qt.Key_Space: case Qt.Key_C: root.copy(row, false); break
            case Qt.Key_P: root.keep(row); break
            case Qt.Key_Delete: root.drop(row); break
            default: event.accepted = false
            }
        }

        delegate: BarPart {
            id: entry
            required property string modelData
            property var row: ({ kind: "entry", id: "", preview: "", isImage: false, key: "" })
            readonly property var _now: root.rows.find(r => r.key === entry.modelData)
            on_NowChanged: if (entry._now) entry.row = entry._now
            readonly property bool pinned: entry.row.kind === "pinned"
            readonly property bool chosen: root.chosen === entry.modelData && list.activeFocus
            readonly property string says: entry.row.isImage ? "Picture" : entry.row.preview
            readonly property bool hex: /^#[0-9a-fA-F]{6}$/.test(entry.row.preview)
            width: list.width
            height: entry.row.isImage ? root.theme.px(68) : root.theme.px(48)
            Component.onCompleted: { if (entry._now) entry.row = entry._now; image.active = entry.row.isImage }
            // A row that joins an open list fades in where it stands.
            Rectangle {
                anchors.fill: parent; radius: root.theme.px(13); color: Theme.surfaceRaised
                opacity: entry.chosen || over.hovered || press.pressed ? 1 : 0
                Behavior on opacity { MotionFade { role: "hover" } }
            }
            HoverHandler { id: over; cursorShape: Qt.PointingHandCursor }
            MouseArea {
                id: press
                objectName: "clip:" + entry.row.preview
                anchors.fill: parent
                Accessible.role: Accessible.Button
                Accessible.name: "Copy " + entry.says
                Accessible.onPressAction: root.copy(entry.row, false)
                onClicked: root.copy(entry.row, false)
            }
            ClippingRectangle {
                id: chip
                x: root.theme.px(9); anchors.verticalCenter: parent.verticalCenter
                width: root.theme.px(entry.row.isImage ? 84 : 32); height: root.theme.px(entry.row.isImage ? 52 : 32); radius: root.theme.px(10)
                color: entry.hex ? entry.row.preview : Theme.surfaceHigh
                BarIcon { anchors.centerIn: parent; visible: !entry.hex && picture.status !== Image.Ready; name: entry.row.isImage ? "image" : "clipboard"; size: root.theme.px(17); color: Theme.textSecondary }
                Loader {
                    id: image
                    active: false
                    sourceComponent: ClipImage { entryId: entry.row.id; isImage: true }
                }
                Image {
                    id: picture
                    anchors.fill: parent
                    source: image.item && image.item.path !== "" ? "file://" + image.item.path : ""
                    sourceSize.width: 2 * width
                    fillMode: Image.PreserveAspectCrop; asynchronous: true
                }
            }
            BarText {
                anchors { left: chip.right; leftMargin: root.theme.px(11); right: tail.left; rightMargin: root.theme.px(6); verticalCenter: parent.verticalCenter }
                k: root.k; text: entry.says; textFormat: Text.PlainText
                font.weight: Font.DemiBold; color: entry.row.isImage ? Theme.textSecondary : Theme.textPrimary
                wrapMode: Text.WrapAtWordBoundaryOrAnywhere; maximumLineCount: 2; elide: Text.ElideRight
            }
            Row {
                id: tail
                anchors { right: parent.right; rightMargin: root.theme.px(6); verticalCenter: parent.verticalCenter }
                BarGlyphButton { visible: over.hovered || entry.chosen; activeFocusOnTab: entry.chosen; icon: "keyboard"; label: "Type it into the window"; onActivated: root.copy(entry.row, true) }
                BarGlyphButton { visible: !entry.row.isImage; activeFocusOnTab: entry.chosen; icon: "pin"; color: entry.pinned ? Theme.active : Theme.textSecondary; label: (entry.pinned ? "Do not keep " : "Keep ") + entry.says; onActivated: { root.keep(entry.row); list.forceActiveFocus() } }
                BarGlyphButton { activeFocusOnTab: entry.chosen; icon: "trash"; label: "Delete " + entry.says; onActivated: { root.drop(entry.row); list.forceActiveFocus() } }
            }
            Rectangle {
                anchors.fill: parent; radius: root.theme.px(13)
                color: "transparent"; border.width: 2; border.color: Theme.accentText
                visible: entry.chosen && InputModality.keyboard
            }
        }
    }
}
