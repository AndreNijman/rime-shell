import QtQuick
import "../"
import "../../"
import "../../apps/kit"

// One line of a page: what it is, what is true of it if that says something its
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
    property bool acts: false           // it does what it says at once, and opens nothing
    readonly property string _end: root.fault ? "Not working" : root.end
    property bool tappable: true
    property bool arrow: false
    property bool strong: false         // the one in use
    property bool lined: root.y > 0
    property bool whole: false          // the line runs under the symbol too
    property color detailInk: PhoneLook.pageSecond
    readonly property alias pressing: area.pressed
    default property alias side: slot.data
    signal tapped()
    signal held()

    readonly property real _start: root.sign !== "" ? root.theme.px(40) : 0
    width: parent ? parent.width : 0
    height: Math.max(root.theme.px(58), words.implicitHeight + root.theme.px(20))
    opacity: root.enabled ? 1 : 0.4

    Accessible.role: root.tappable ? Accessible.Button : Accessible.StaticText
    Accessible.name: root.label + (root.detail !== "" ? ", " + root.detail : "") + (root._end !== "" ? ", " + root._end : "")
    Accessible.onPressAction: if (root.tappable) root.tapped()

    RowGround { pressed: root.tappable && area.pressed && area.containsMouse; first: !root.lined; inset: root.whole ? 0 : root._start }
    LineSign {
        visible: root.sign !== ""; name: root.sign; ink: PhoneLook.pageInk; line: 1.9
        width: root.theme.px(24); height: width; anchors.verticalCenter: parent.verticalCenter
    }
    Column {
        id: words
        anchors { left: parent.left; leftMargin: root._start; right: slot.left; rightMargin: slot.width > 0 ? root.theme.px(12) : 0; verticalCenter: parent.verticalCenter }
        Line { width: parent.width; maximumLineCount: 2; elide: Text.ElideRight; text: root.label; strong: root.strong; color: root.acts ? PhoneLook.appAccent : PhoneLook.pageInk }
        Line { width: parent.width; visible: text !== ""; text: root.detail; size: PhoneLook.text.detail; quiet: true; color: root.detailInk }
    }
    MouseArea {
        id: area
        x: -root.theme.px(PhoneLook.margin); width: parent.width - 2 * x; height: parent.height
        enabled: root.tappable
        onClicked: root.tapped()
        pressAndHoldInterval: 450; onPressAndHold: root.held()
    }
    Row {
        id: slot
        anchors { right: parent.right; verticalCenter: parent.verticalCenter }
        spacing: root.theme.px(10)
        Line { visible: root._end !== ""; anchors.verticalCenter: parent.verticalCenter; width: Math.min(implicitWidth, root.width * 0.5); text: root._end; size: PhoneLook.text.plain; quiet: true; color: root.fault ? PhoneLook.appAccent : PhoneLook.pageSecond; wrapMode: Text.NoWrap; elide: Text.ElideRight }
        LineSign { visible: root.strong; anchors.verticalCenter: parent.verticalCenter; name: "check"; ink: PhoneLook.appAccent; width: root.theme.px(22); height: width }
        Chevron { visible: root.arrow; anchors.verticalCenter: parent.verticalCenter }
    }
}
