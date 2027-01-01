import QtQuick
import "../"
import "../../"
import "../../components/controls"

// A row of choices with one marker behind the chosen one. The marker's front
// edge runs ahead and its back edge follows, so it stretches on the way.
BarPart {
    id: root
    property var    options: []          // [{key, label}]
    property string current: ""
    property bool   bare: false          // without the plate behind the row
    property bool   pages: false         // they lead to pages, not to a setting
    signal picked(string key)
    function cell(key) { return cells.itemAt(root.options.findIndex(o => o.key === key)) }

    implicitHeight: root.theme.px(36)
    height: implicitHeight

    readonly property real _in: root.theme.px(3)
    readonly property real _gap: root.theme.px(2)
    readonly property real _cell: (root.width - 2 * root._in - root._gap * Math.max(0, root.options.length - 1)) / Math.max(1, root.options.length)
    readonly property int  _at: root.options.findIndex(o => o.key === root.current)
    property int  _was: 0
    property bool _right: true
    on_AtChanged: { root._right = root._at >= root._was; root._was = root._at }
    readonly property bool _live: root._panel !== null && root._panel.shown

    Rectangle { visible: !root.bare; anchors.fill: parent; radius: root.theme.px(11); color: Theme.surfaceRaised }
    SpringFollower { id: left;  live: root._live; role: root._right ? "markerTrail" : "markerLead"; target: root._in + Math.max(0, root._at) * (root._cell + root._gap) }
    SpringFollower { id: right; live: root._live; role: root._right ? "markerLead" : "markerTrail"; target: root._in + Math.max(0, root._at) * (root._cell + root._gap) + root._cell }
    Rectangle {
        objectName: "tabMarker"
        visible: root._at >= 0
        x: left.value; width: Math.max(0, right.value - left.value)
        y: root._in; height: parent.height - 2 * root._in
        radius: root.theme.px(8)
        color: Theme.surfaceSelected
    }
    Repeater {
        id: cells
        model: root.options
        RimePressable {
            id: cell
            required property var modelData
            required property int index
            readonly property bool chosen: modelData.key === root.current
            objectName: "tab:" + modelData.key
            x: root._in + index * (root._cell + root._gap); y: root._in
            width: root._cell; height: root.height - 2 * root._in
            radius: root.theme.px(8)
            pressedScale: Motion.reduced ? 1 : 0.96
            Accessible.role: root.pages ? Accessible.PageTab : Accessible.RadioButton
            Accessible.name: modelData.label
            Accessible.checkable: !root.pages
            Accessible.checked: cell.chosen
            Accessible.selected: cell.chosen
            onActivated: if (!cell.chosen) root.picked(modelData.key)
            Keys.onLeftPressed: function (event) {
                const i = cell.index - 1
                if (i >= 0) {
                    const prev = cells.itemAt(i)
                    if (prev) { prev.forceActiveFocus(Qt.TabFocusReason); root.picked(root.options[i].key) }
                    event.accepted = true
                }
            }
            Keys.onRightPressed: function (event) {
                const i = cell.index + 1
                if (i < root.options.length) {
                    const next = cells.itemAt(i)
                    if (next) { next.forceActiveFocus(Qt.TabFocusReason); root.picked(root.options[i].key) }
                    event.accepted = true
                }
            }
            BarText {
                anchors.fill: parent
                horizontalAlignment: Text.AlignHCenter
                k: root.k; text: cell.modelData.label
                font.weight: Font.DemiBold
                elide: Text.ElideRight
                color: cell.chosen || cell.hovered ? Theme.textPrimary : Theme.textSecondary
                Behavior on color { MotionColor { role: "state" } }
            }
            RimeFocusRing { target: cell }
        }
    }
}
