import QtQuick
import "../"
import "../services"

// The white circle at the end of home's dock, and the app list's search field it
// grows into. On home it is only looked at: what takes the tap is under it
// (HomeView). It goes up with the keyboard.
Rectangle {
    id: root
    readonly property ThemeSet theme: Phone.theme
    property bool pressed: false
    property real low: 0            // with the dock, as that comes up from below
    readonly property alias text: field.text
    readonly property string term: field.text.trim()
    signal accepted()
    function clear() { field.text = "" }

    readonly property real grown: MobileState.drawer
    readonly property real above: Phone.navHeight + root.theme.px(22) + raise.value      // what is under it
    height: root.theme.px(56); radius: height / 2
    width: height + (parent.width - root.theme.px(2 * PhoneLook.pad) - height) * root.grown
    anchors { right: parent.right; rightMargin: root.theme.px(PhoneLook.pad); bottom: parent.bottom; bottomMargin: root.above }
    color: PhoneLook.navLit
    enabled: MobileState.drawer > 0 && !MobileState.drawerLeaving
    transform: Translate { y: root.low }
    scale: root.pressed && Motion.pressScale < 1 ? 0.96 : 1
    Behavior on scale { NumberAnimation { duration: root.pressed ? Motion.softPress : Motion.softLift; easing.type: Easing.BezierSpline; easing.bezierCurve: Motion.soft } }

    readonly property real wanted: OskService.open && MobileState.drawerOpen ? OskService.height - root.theme.px(12) : 0
    onWantedChanged: raise.run(root.wanted)
    Glide { id: raise; role: "homeBack"; epsilon: 0.5 }

    Connections {
        target: MobileState
        function onSearchAsked() { field.forceActiveFocus() }
        function onDrawerClosed() { field.focus = false }
        // Once it is out of sight: laying all the apps out again as the finger
        // lets go would hold up the first frame of its way out.
        function onDrawerChanged() { if (MobileState.drawer === 0) field.text = "" }
    }
    MouseArea { anchors.fill: parent; onClicked: field.forceActiveFocus() }
    TextInput {
        id: field
        anchors { left: parent.left; leftMargin: root.theme.px(24); right: end.left; rightMargin: root.theme.px(8); top: parent.top; bottom: parent.bottom }
        opacity: Math.max(0, 2 * root.grown - 1); visible: opacity > 0
        verticalAlignment: TextInput.AlignVCenter
        clip: true
        color: PhoneLook.navLitInk; selectionColor: PhoneLook.navLitInk; selectedTextColor: PhoneLook.navLit
        font.family: PhoneLook.font; font.pixelSize: root.theme.fs(PhoneLook.text.row); font.weight: Font.Medium
        inputMethodHints: Qt.ImhNoPredictiveText | Qt.ImhNoAutoUppercase
        Accessible.role: Accessible.EditableText
        Accessible.name: "Search apps"
        onAccepted: root.accepted()
        // Still, and there only with the keyboard: a blinking one draws twice a second.
        cursorDelegate: Rectangle { width: root.theme.px(2); color: PhoneLook.navLitInk; visible: field.activeFocus && OskService.open }
        Keys.onEscapePressed: MobileState.setDrawer(false)
        Text {
            visible: field.text === "" && field.preeditText === ""
            anchors { fill: parent; leftMargin: field.activeFocus && OskService.open ? root.theme.px(4) : 0 }
            verticalAlignment: Text.AlignVCenter
            text: "Search"; color: PhoneLook.placeholder; font: field.font
        }
    }
    // The magnifier, and with something written the way to be rid of it.
    TouchButton {
        id: end
        anchors { right: parent.right; rightMargin: root.theme.px(5); verticalCenter: parent.verticalCenter }
        width: root.theme.px(46); height: width
        readonly property bool clears: field.text !== ""
        name: clears ? "Clear" : "Search"
        opacity: 1          // on home it only can't be pressed
        onTapped: if (clears) root.clear(); else field.forceActiveFocus()
        Rectangle { anchors.fill: parent; radius: width / 2; color: PhoneLook.navLitInk; opacity: root.grown }
        LineSign { anchors.centerIn: parent; width: root.theme.px(22); height: width; name: end.clears ? "close" : "search"; ink: root.grown > 0.5 ? PhoneLook.navLit : PhoneLook.navLitInk }
    }
}
