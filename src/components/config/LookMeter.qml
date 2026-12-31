import QtQuick
import "../../"

// How full something is: a name, what it says about itself, and a bar.
Item {
    id: root
    readonly property ThemeSet theme: ThemeSet { scale: Theme.factorForSize(Screen.width, Screen.height) }

    property string label:  ""
    property string detail: ""     // after the name, quieter
    property string status: ""     // at the right
    property real   value:  0      // 0 to 1
    property string tone:   ""     // SettingsLook's tones; plain is the text colour

    function flash() {}

    width: parent ? parent.width : 0
    implicitHeight: theme.px(62)
    height: implicitHeight

    Accessible.role: Accessible.ProgressBar
    Accessible.name: root.label + (root.detail !== "" ? " " + root.detail : "")
    Accessible.description: root.status

    Rectangle { visible: root.y > 1; width: parent.width; height: 1; color: SettingsLook.line }
    Text {
        id: name
        anchors { left: parent.left; top: parent.top; topMargin: theme.px(14) }
        text: root.label
        textFormat: Text.PlainText
        font.family: Theme.fontUi; font.pixelSize: theme.fs(13.5); font.weight: Font.DemiBold
        color: Theme.textPrimary
    }
    Text {
        anchors { left: name.right; leftMargin: theme.px(8); right: said.left; rightMargin: theme.px(12); baseline: name.baseline }
        text: root.detail
        textFormat: Text.PlainText
        elide: Text.ElideMiddle
        font.family: Theme.fontUi; font.pixelSize: theme.fs(13)
        color: SettingsLook.dim
    }
    Text {
        id: said
        anchors { right: parent.right; baseline: name.baseline }
        text: root.status
        font.family: Theme.fontUi; font.pixelSize: theme.fs(13)
        color: SettingsLook.dim
    }
    Rectangle {
        anchors { left: parent.left; right: parent.right; top: name.bottom; topMargin: theme.px(9) }
        height: theme.px(6)
        radius: height / 2
        color: SettingsLook.buttonHover
        Rectangle {
            width: root.value > 0 ? Math.max(height, parent.width * Math.min(1, root.value)) : 0
            height: parent.height
            radius: height / 2
            color: root.tone === "" ? Theme.textPrimary : SettingsLook.tone(root.tone)
            Behavior on width { MotionMove { role: "page" } }
            Behavior on color { MotionColor { role: "state" } }
        }
    }
}
