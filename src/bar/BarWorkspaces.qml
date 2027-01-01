import QtQuick
import "../"

// The workspaces as numbers: the ones with windows, the one you are on and one
// that asks for you. An empty one folds away and its neighbours close up.
Item {
    id: root
    readonly property ThemeSet theme: ThemeSet { scale: Theme.factorForSize(Screen.width, Screen.height) }
    required property color ink
    required property bool  onLight

    // The compositor's list; where it has fixed places (Hyprland), every place,
    // so a number keeps its item and can grow in and fold away.
    readonly property var entries: {
        const live = CompositorService.workspaces, slots = CompositorService.workspaceSlots
        if (slots <= 0) return live
        const byId = ({})
        let last = slots
        for (const w of live) { byId[w.id] = w; if (w.id > last && w.id <= 99) last = w.id }
        const out = []
        for (let n = 1; n <= last; n++)
            out.push(byId[n] || { id: n, idx: n, ref: n, name: String(n), isFocused: false, isUrgent: false, occupied: false })
        return out
    }

    width: row.width; height: row.height
    property bool _ready: false
    Component.onCompleted: Qt.callLater(() => root._ready = true)

    // The one line under the number you are on. It stretches to the next: the
    // end in front runs ahead and the other follows.
    readonly property int hereIndex: root.entries.findIndex(w => w.isFocused)
    readonly property Item hereItem: numbers.count > root.hereIndex && root.hereIndex >= 0 ? numbers.itemAt(root.hereIndex) : null
    readonly property real hereX: root.hereItem ? root.hereItem.x + root.hereItem.width / 2 : 0
    property bool _onwards: true
    property real _wasX: 0
    onHereXChanged: { root._onwards = root.hereX > root._wasX; root._wasX = root.hereX }
    SpringFollower { id: lineL; role: root._onwards ? "markerTrail" : "markerLead"; target: root.hereX - root.theme.px(6) }
    SpringFollower { id: lineR; role: root._onwards ? "markerLead" : "markerTrail"; target: root.hereX + root.theme.px(6) }
    Rectangle {
        objectName: "barHere"
        visible: root.hereItem !== null
        x: lineL.value
        width: Math.max(root.theme.px(2), lineR.value - lineL.value)
        y: root.height - root.theme.px(7)
        height: root.theme.px(2); radius: height / 2
        color: root.ink
    }

    Row {
        id: row
        Repeater {
            id: numbers
            // A count, not the list: a list would rebuild every number on each switch.
            model: root.entries.length
            delegate: Item {
                id: slot
                required property int index
                readonly property var  entry:  root.entries[slot.index]
                readonly property bool here:   slot.entry ? slot.entry.isFocused : false
                readonly property bool urgent: slot.entry ? slot.entry.isUrgent : false
                readonly property bool shown:  slot.here || slot.urgent || (slot.entry ? slot.entry.occupied : false)
                readonly property string name: slot.entry ? String(slot.entry.idx !== undefined ? slot.entry.idx : slot.entry.name) : ""
                readonly property SpringFollower _there: SpringFollower { id: thereSpring; target: slot.shown ? 1 : 0; epsilon: 0.002 }
                readonly property real there: Math.max(0, Math.min(1, slot._there.value))
                Component.onCompleted: if (root._ready && slot.shown) { thereSpring.value = 0; thereSpring.velocity = 0 }

                width: slot.there * button.width
                height: button.height
                clip: slot.there < 0.999
                visible: slot.there > 0.001

                BarButton {
                    id: button
                    objectName: "barWorkspace"
                    anchors.centerIn: parent
                    ink: root.ink
                    label: "Workspace " + slot.name
                    tip: ""
                    interactive: slot.shown
                    opacity: slot.there
                    transform: Scale {
                        origin.x: button.width / 2; origin.y: button.height / 2
                        xScale: 0.65 + 0.35 * slot.there; yScale: xScale
                    }
                    Accessible.checkable: true
                    Accessible.checked: slot.here
                    onActivated: if (slot.entry) CompositorService.focusWorkspace(slot.entry.ref)
                    BarText {
                        k: root.theme.scale
                        text: slot.name
                        color: slot.urgent && !slot.here ? Theme.statusOn("danger", root.onLight) : root.ink
                        opacity: slot.here || slot.urgent ? 1 : 0.8
                        font.weight: slot.here || slot.urgent ? Font.Bold : Font.Medium
                    }
                }
            }
        }
    }
}
