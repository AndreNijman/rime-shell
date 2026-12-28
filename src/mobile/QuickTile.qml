import QtQuick
import "../"

// One switch in the shade. Held, or tapped on its arrow, it opens what it has
// more of (the networks, the devices).
Item {
    id: root

    readonly property ThemeSet theme: Phone.theme
    property string glyph: ""
    property string label: ""
    property string detail: ""
    property bool on: false
    property string more: ""        // a sheet's name
    height: root.theme.px(60)
    opacity: root.enabled ? 1 : 0.4

    signal toggled()

    readonly property color ink: root.on ? Theme.onAccent : Theme.textPrimary

    Accessible.role: Accessible.CheckBox
    Accessible.name: root.label
    Accessible.checked: root.on
    Accessible.onPressAction: root.toggled()

    scale: area.pressed ? Motion.pressScale : 1
    Behavior on scale { NumberAnimation { duration: area.pressed ? Motion.pressIn : Motion.pressOut } }

    Rectangle {
        anchors.fill: parent
        radius: root.theme.px(20)
        color: root.on ? Theme.active : Theme.surfaceHigh
        Behavior on color { ColorAnimation { duration: Motion.state } }
    }
    Text {
        id: icon
        anchors { left: parent.left; leftMargin: root.theme.px(14); verticalCenter: parent.verticalCenter }
        width: root.theme.px(26); horizontalAlignment: Text.AlignHCenter    // icons differ in width, the names line up
        text: root.glyph; color: root.ink
        font.family: Theme.fontIcon; font.pixelSize: root.theme.fs(22)
    }
    Column {
        anchors { left: icon.right; leftMargin: root.theme.px(10); right: arrow.visible ? arrow.left : parent.right
                  rightMargin: arrow.visible ? 0 : root.theme.px(12); verticalCenter: parent.verticalCenter }
        Text {
            width: parent.width; elide: Text.ElideRight
            text: root.label; color: root.ink
            font.family: PhoneLook.font; font.pixelSize: root.theme.fs(15); font.weight: Font.DemiBold
        }
        Text {
            visible: root.detail !== ""
            width: parent.width; elide: Text.ElideRight
            text: root.detail; color: root.ink; opacity: 0.8
            font.family: PhoneLook.font; font.pixelSize: root.theme.fs(12)
        }
    }
    MouseArea {
        id: area
        anchors.fill: parent
        onClicked: { Haptics.play("tick"); root.toggled() }
        pressAndHoldInterval: 450
        onPressAndHold: { Haptics.play("click"); if (root.more !== "") MobileState.openSheet(root.more); else root.toggled() }
    }
    TouchButton {
        id: arrow
        visible: root.more !== ""
        anchors { right: parent.right; verticalCenter: parent.verticalCenter }
        height: parent.height
        glyph: "󰅂"; ink: root.ink; name: root.label + " settings"
        onTapped: MobileState.openSheet(root.more)
    }
}
