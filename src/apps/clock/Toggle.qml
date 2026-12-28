import QtQuick
import "../../"
import "../../mobile"
import "../kit"

// An on and off switch, with a finger's worth of room around it.
Item {
    id: root
    readonly property ThemeSet theme: Phone.theme
    property bool on: false
    property string name: ""
    // On the coloured block it is drawn in the block's own ink.
    property bool onBlock: false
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
        radius: height / 2; color: "transparent"; border.width: root.theme.px(2); border.color: Look.accent
    }
    Switch {
        id: knob
        anchors.centerIn: parent
        on: root.on
        lit: root.onBlock ? Look.blockInk : Look.main; litInk: root.onBlock ? PhoneLook.navLit : Look.mainInk
        off: root.onBlock ? Look.blockBar : Look.chosen; offInk: root.onBlock ? PhoneLook.navLit : Look.knob
    }
    MouseArea { anchors.fill: parent; onClicked: root.toggled() }
}
