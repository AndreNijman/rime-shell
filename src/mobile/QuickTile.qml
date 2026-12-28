import QtQuick
import "../"

// A switch with more behind it: its sign turns it on and off, the rest of it
// opens the list (the networks, the devices).
Item {
    id: root

    readonly property ThemeSet theme: Phone.theme
    property string sign: ""
    property string label: ""
    property string detail: ""
    property bool on: false
    property string more: ""        // a sheet's name
    height: root.theme.px(66)
    opacity: root.enabled ? 1 : 0.45

    signal toggled()

    Accessible.role: Accessible.CheckBox
    Accessible.name: root.label + ", " + root.detail
    Accessible.checked: root.on
    Accessible.onPressAction: root.toggled()

    scale: area.pressed && Motion.pressScale < 1 ? 0.97 : 1
    Behavior on scale { NumberAnimation { duration: area.pressed ? Math.min(60, Motion.pressIn) : Motion.pressOut } }

    Rectangle { anchors.fill: parent; radius: root.theme.px(PhoneLook.corner.tile); color: PhoneLook.surface }
    Rectangle {
        id: spot
        anchors { left: parent.left; leftMargin: root.theme.px(9); verticalCenter: parent.verticalCenter }
        width: root.theme.px(48); height: width; radius: width / 2
        color: root.on ? PhoneLook.lit : PhoneLook.raised
        LineSign { anchors.centerIn: parent; width: root.theme.px(24); height: width; name: root.sign; ink: root.on ? PhoneLook.backdrop : PhoneLook.ink }
    }
    Column {
        anchors { left: spot.right; leftMargin: root.theme.px(12); right: parent.right; rightMargin: root.theme.px(14); verticalCenter: parent.verticalCenter }
        Text {
            width: parent.width; elide: Text.ElideRight
            text: root.label; color: PhoneLook.ink
            font.family: PhoneLook.font; font.pixelSize: root.theme.fs(PhoneLook.text.name); font.weight: Font.DemiBold
        }
        Text {
            visible: root.detail !== ""
            width: parent.width; elide: Text.ElideRight; textFormat: Text.PlainText
            text: root.detail; color: PhoneLook.second
            font.family: PhoneLook.font; font.pixelSize: root.theme.fs(PhoneLook.text.state)
        }
    }
    MouseArea {
        id: area
        anchors.fill: parent
        onClicked: m => {
            if (m.x < spot.x + spot.width + root.theme.px(6)) { Haptics.play("tick"); root.toggled() }
            else MobileState.openSheet(root.more)
        }
        pressAndHoldInterval: 450
        onPressAndHold: { Haptics.play("click"); MobileState.openSheet(root.more) }
    }
}
