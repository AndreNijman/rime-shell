import QtQuick
import "../"

// A thing a finger presses: the shell's press language (the dip, the state
// layer) without hover, at a touch size. `glyph` and `label` draw a plain
// button; put children in it for anything else.
Item {
    id: root

    readonly property ThemeSet theme: Phone.theme
    property string glyph: ""
    property string label: ""
    property string name: root.label          // what a screen reader says
    property int glyphSize: root.theme.fs(22)
    property color ink: Theme.textPrimary
    property color fill: "transparent"
    property real radius: root.height / 2
    readonly property bool pressed: area.pressed && area.containsMouse

    signal tapped()
    signal held()

    implicitWidth: Math.max(Phone.touch, row.implicitWidth + (root.label !== "" ? root.theme.px(36) : 0))
    implicitHeight: Phone.touch
    opacity: root.enabled ? 1 : 0.38

    Accessible.role: Accessible.Button
    Accessible.name: root.name
    Accessible.onPressAction: root.tapped()

    scale: root.pressed ? Motion.pressScale : 1
    Behavior on scale { NumberAnimation { duration: root.pressed ? Motion.pressIn : Motion.pressOut } }

    Rectangle {
        anchors.fill: parent
        radius: root.radius
        color: root.fill
        Rectangle {
            anchors.fill: parent
            radius: parent.radius
            color: Theme.textPrimary
            opacity: root.pressed ? 0.12 : 0
            Behavior on opacity { NumberAnimation { duration: Motion.hover } }
        }
    }
    Row {
        id: row
        anchors.centerIn: parent
        spacing: root.theme.px(8)
        Text {
            visible: root.glyph !== ""
            anchors.verticalCenter: parent.verticalCenter
            text: root.glyph; color: root.ink
            font.family: Theme.fontIcon; font.pixelSize: root.glyphSize
        }
        Text {
            visible: root.label !== ""
            anchors.verticalCenter: parent.verticalCenter
            text: root.label; color: root.ink
            font.family: Theme.fontUi; font.pixelSize: root.theme.fs(15); font.weight: Font.DemiBold
        }
    }
    MouseArea {
        id: area
        anchors.fill: parent
        onClicked: root.tapped()
        pressAndHoldInterval: 450
        onPressAndHold: root.held()
    }
}
