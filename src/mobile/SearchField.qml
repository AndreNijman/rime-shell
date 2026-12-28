import QtQuick
import "../"
import "../services"

// The search field of home and of the app list. On home it is only looked at:
// what takes the tap is under it (HomeView). It goes up with the keyboard.
Rectangle {
    id: root
    readonly property ThemeSet theme: Phone.theme
    property bool pressed: false
    readonly property alias text: field.text
    readonly property string term: field.text.trim()
    signal accepted()
    function clear() { field.text = "" }

    anchors { left: parent.left; right: parent.right; bottom: parent.bottom; leftMargin: root.theme.px(PhoneLook.margin)
              rightMargin: root.theme.px(SettingsService.navButtons && !MobileState.drawerOpen ? 78 : 22)
              bottomMargin: Phone.navHeight + root.theme.px(4) + raise.value }
    height: Phone.touch; radius: height / 2
    color: PhoneLook.surface
    enabled: MobileState.drawer > 0 && !MobileState.drawerLeaving
    scale: root.pressed && Motion.pressScale < 1 ? 0.97 : 1
    Behavior on scale { NumberAnimation { duration: root.pressed ? 60 : Motion.pressOut } }

    readonly property real wanted: OskService.open && MobileState.drawerOpen ? OskService.height + root.theme.px(6) : 0
    onWantedChanged: raise.run(root.wanted)
    Glide { id: raise; role: "release"; epsilon: 0.5 }

    Connections {
        target: MobileState
        function onSearchAsked() { field.forceActiveFocus() }
        function onDrawerClosed() { field.focus = false }
        // Once it is out of sight: laying all the apps out again as the finger
        // lets go would hold up the first frame of its way out.
        function onDrawerChanged() { if (MobileState.drawer === 0) field.text = "" }
    }
    MouseArea { anchors.fill: parent; onClicked: field.forceActiveFocus() }
    LineSign {
        id: glass
        anchors { left: parent.left; leftMargin: root.theme.px(17); verticalCenter: parent.verticalCenter }
        width: root.theme.px(21); height: width; name: "search"; ink: PhoneLook.ink
    }
    TextInput {
        id: field
        anchors { left: glass.right; leftMargin: root.theme.px(11); right: clear.left; top: parent.top; bottom: parent.bottom }
        verticalAlignment: TextInput.AlignVCenter
        clip: true
        color: PhoneLook.ink; selectionColor: PhoneLook.accent; selectedTextColor: PhoneLook.backdrop
        font.family: PhoneLook.font; font.pixelSize: root.theme.fs(PhoneLook.text.entry); font.weight: Font.Medium
        inputMethodHints: Qt.ImhNoPredictiveText | Qt.ImhNoAutoUppercase
        Accessible.role: Accessible.EditableText
        Accessible.name: "Search apps"
        onAccepted: root.accepted()
        // Still, and there only with the keyboard: a blinking one draws twice a second.
        cursorDelegate: Rectangle { width: root.theme.px(2); color: PhoneLook.accent; visible: field.activeFocus && OskService.open }
        Keys.onEscapePressed: MobileState.setDrawer(false)
        Text {
            visible: field.text === "" && field.preeditText === ""
            anchors { fill: parent; leftMargin: field.activeFocus && OskService.open ? root.theme.px(4) : 0 }
            verticalAlignment: Text.AlignVCenter
            text: "Search"; color: PhoneLook.second; font: field.font
        }
    }
    TouchButton {
        id: clear
        anchors { right: parent.right; verticalCenter: parent.verticalCenter }
        visible: field.text !== ""
        width: visible ? implicitWidth : 0
        name: "Clear"
        onTapped: root.clear()
        LineSign { anchors.centerIn: parent; width: root.theme.px(21); height: width; name: "close"; ink: PhoneLook.ink }
    }
}
