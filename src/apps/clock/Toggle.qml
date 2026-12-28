import QtQuick
import "../../"
import "../../mobile"

// An on and off switch, with a finger's worth of room around it.
Item {
    id: root
    readonly property ThemeSet theme: Phone.theme
    property bool on: false
    property string name: ""
    signal toggled()
    implicitWidth: root.theme.px(64); implicitHeight: Phone.touch
    Accessible.role: Accessible.CheckBox
    Accessible.name: root.name
    Accessible.checked: root.on
    Accessible.onPressAction: root.toggled()
    activeFocusOnTab: Phone.desk
    Keys.onSpacePressed: root.toggled()
    Keys.onReturnPressed: root.toggled()
    Rectangle {
        anchors { fill: knob; margins: -root.theme.px(4) }
        visible: Phone.desk && root.activeFocus
        radius: height / 2; color: "transparent"; border.width: root.theme.px(2); border.color: Theme.active
    }
    Rectangle {
        id: knob
        anchors.centerIn: parent
        width: root.theme.px(52); height: root.theme.px(32); radius: height / 2
        color: root.on ? Theme.active : Theme.surfaceSelected
        Rectangle {
            readonly property real gap: root.theme.px(4)
            width: parent.height - 2 * gap; height: width; radius: width / 2; y: gap
            x: root.on ? parent.width - width - gap : gap
            color: root.on ? Theme.onAccent : Theme.textSecondary
            Behavior on x { NumberAnimation { duration: Motion.valueFollow } }
        }
    }
    MouseArea { anchors.fill: parent; onClicked: root.toggled() }
}
