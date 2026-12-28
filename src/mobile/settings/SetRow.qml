import QtQuick
import "../"
import "../../"
import "../../apps/kit"

// One line of a card: what it is, what is true of it if that says something its
// name does not, and on the right a value, an arrow where a page opens, or
// whatever is put in it. It draws the line above itself.
Item {
    id: root
    readonly property ThemeSet theme: Phone.theme
    property string sign: ""            // only where a page is found by its symbol
    property string label: ""
    property string detail: ""
    property string end: ""
    property bool fault: false          // the phone has no such thing that works
    readonly property string _end: root.fault ? "Not working" : root.end
    property bool tappable: true
    property bool arrow: false
    property bool strong: false         // the one in use
    property bool lined: root.y > 0
    property color detailInk: PhoneLook.pageSecond
    readonly property alias pressing: area.pressing
    default property alias side: slot.data
    signal tapped()
    signal held()

    readonly property real _start: root.sign !== "" ? circle.x + circle.width + root.theme.px(PhoneLook.edge) : 0
    width: parent ? parent.width : 0
    height: Math.max(root.theme.px(64), words.implicitHeight + 2 * root.theme.px(PhoneLook.edge))
    opacity: root.enabled ? 1 : 0.4

    Accessible.role: root.tappable ? Accessible.Button : Accessible.StaticText
    Accessible.name: root.label + (root.detail !== "" ? ", " + root.detail : "") + (root._end !== "" ? ", " + root._end : "")
    Accessible.onPressAction: if (root.tappable) root.tapped()

    SetGround { id: ground; pressed: root.tappable && area.pressing; lined: root.lined; start: root._start }
    Rectangle {
        id: circle
        visible: root.sign !== ""
        x: -root.theme.px(PhoneLook.tight); anchors.verticalCenter: parent.verticalCenter
        width: root.theme.px(42); height: width; radius: width / 2; color: PhoneLook.pageHigh
        LineSign { anchors.centerIn: parent; name: root.sign; ink: PhoneLook.pageInk; line: 1.9; width: root.theme.px(20); height: width }
    }
    Column {
        id: words
        anchors { left: parent.left; leftMargin: root._start; right: slot.left; rightMargin: slot.width > 0 ? root.theme.px(PhoneLook.edge) : 0; verticalCenter: parent.verticalCenter }
        Line { width: parent.width; maximumLineCount: 2; elide: Text.ElideRight; text: root.label }
        Line { width: parent.width; visible: text !== ""; text: root.detail; size: PhoneLook.text.small; quiet: true; color: root.detailInk }
    }
    MouseArea {
        id: area
        // A finger that goes sideways is on its way back, or slipped: not a tap.
        property real x0: 0
        property bool slipped: false
        readonly property bool pressing: area.pressed && area.containsMouse && !area.slipped
        x: -ground.reach; width: parent.width - 2 * x; height: parent.height
        enabled: root.tappable
        onPressed: m => { area.x0 = m.x; area.slipped = false }
        onPositionChanged: m => { if (Math.abs(m.x - area.x0) > root.theme.px(PhoneLook.edge)) area.slipped = true }
        onClicked: if (!area.slipped) root.tapped()
        pressAndHoldInterval: 450; onPressAndHold: if (!area.slipped) root.held()
    }
    Row {
        id: slot
        anchors { right: parent.right; verticalCenter: parent.verticalCenter }
        spacing: root.theme.px(PhoneLook.gap)
        Line { visible: root._end !== ""; anchors.verticalCenter: parent.verticalCenter; width: Math.min(implicitWidth, root.width * 0.5); text: root._end; size: PhoneLook.text.small; quiet: true; wrapMode: Text.NoWrap; elide: Text.ElideRight }
        LineSign { visible: root.strong; anchors.verticalCenter: parent.verticalCenter; name: "check"; ink: PhoneLook.pageInk; width: root.theme.px(22); height: width }
        Chevron { visible: root.arrow; anchors.verticalCenter: parent.verticalCenter }
    }
}
