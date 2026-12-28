import QtQuick
import "../"

// A thing a finger presses: the shell's press language (the dip, the state
// layer) without hover, at a touch size. On a desktop (Phone.desk) it also
// answers the mouse and the keyboard. `glyph` and `label` draw a plain
// button; put children in it for anything else.
Item {
    id: root

    readonly property ThemeSet theme: Phone.theme
    property string glyph: ""
    property string label: ""
    property string name: root.label          // what a screen reader says
    property bool trailingGlyph: false      // after the label
    property int glyphSize: root.theme.fs(22)
    property color ink: Theme.textPrimary
    property color fill: "transparent"
    property color ring: "transparent"  // a line around one that isn't filled
    property real radius: root.height / 2
    property real leading: -1           // set: what it shows starts this far in, not in the middle
    readonly property bool pressed: area.pressed && area.containsMouse

    signal tapped()
    signal held()

    implicitWidth: Math.max(Phone.touch, row.implicitWidth + (root.label !== "" ? root.theme.px(36) : 0))
    implicitHeight: Phone.touch
    opacity: root.enabled ? 1 : 0.38

    Accessible.role: Accessible.Button
    Accessible.name: root.name
    Accessible.onPressAction: root.tapped()
    Accessible.focusable: Phone.desk

    activeFocusOnTab: Phone.desk && root.enabled
    Keys.enabled: Phone.desk
    Keys.onPressed: e => { if ([Qt.Key_Space, Qt.Key_Return, Qt.Key_Enter].includes(e.key) && !e.isAutoRepeat) { e.accepted = true; root.tapped() } }

    // Deeper and sooner than under a pointer: the finger covers most of it.
    scale: root.pressed && Motion.pressScale < 1 ? 0.96 : 1
    Behavior on scale { NumberAnimation { duration: root.pressed ? Motion.softPress : Motion.softLift; easing.type: Easing.BezierSpline; easing.bezierCurve: Motion.soft } }

    Rectangle {
        anchors.fill: parent
        radius: root.radius
        color: root.fill
        border.width: root.ring.a > 0 ? 1 : 0; border.color: root.ring
        Rectangle {
            anchors.fill: parent
            radius: parent.radius
            color: root.ink
            opacity: root.pressed ? 0.12 : area.hoverEnabled && area.containsMouse ? 0.06 : 0
            Behavior on opacity { NumberAnimation { duration: Motion.hover } }
        }
    }
    Rectangle {
        anchors { fill: parent; margins: -root.theme.px(3) }
        visible: Phone.desk && root.activeFocus
        radius: root.radius + root.theme.px(3); color: "transparent"
        border.width: root.theme.px(2); border.color: Theme.active
    }
    Row {
        id: row
        x: root.leading >= 0 ? root.leading : (parent.width - width) / 2
        anchors.verticalCenter: parent.verticalCenter
        spacing: root.theme.px(8)
        layoutDirection: root.trailingGlyph ? Qt.RightToLeft : Qt.LeftToRight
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
            font.family: Phone.desk ? Theme.fontUi : PhoneLook.font; font.pixelSize: root.theme.fs(PhoneLook.text.small); font.weight: Font.Medium
        }
    }
    MouseArea {
        id: area
        anchors.fill: parent
        hoverEnabled: Phone.desk
        onClicked: root.tapped()
        pressAndHoldInterval: 450
        onPressAndHold: root.held()
    }
}
