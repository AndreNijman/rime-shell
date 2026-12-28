import QtQuick
import "../"

// A row in a sheet: an icon, a line, what is true of it, and a tap.
Item {
    id: root
    property var tones: PhoneLook.paper      // or PhoneLook.panel
    readonly property ThemeSet theme: Phone.theme
    property string glyph: ""
    property string label: ""
    property string detail: ""
    property bool strong: false
    property real spare: 0              // kept free at the right, for a button put there
    property color ink: root.strong ? root.tones.strong : root.tones.ink
    height: root.theme.px(58)
    signal tapped()
    signal held()

    Accessible.role: Accessible.Button
    Accessible.name: root.label + (root.detail !== "" ? ", " + root.detail : "")
    Accessible.onPressAction: root.tapped()

    Rectangle { anchors.fill: parent; radius: root.theme.px(16); color: root.tones.ink; opacity: area.pressed ? 0.1 : 0 }
    Text {
        id: icon
        anchors { left: parent.left; leftMargin: root.theme.px(8); verticalCenter: parent.verticalCenter }
        text: root.glyph; color: root.ink; font.family: Theme.fontIcon; font.pixelSize: root.theme.fs(22)
    }
    Column {
        anchors { left: parent.left; leftMargin: root.theme.px(48); right: parent.right; rightMargin: root.theme.px(8) + root.spare; verticalCenter: parent.verticalCenter }
        Text { width: parent.width; elide: Text.ElideRight; text: root.label; color: root.ink; textFormat: Text.PlainText
               font.family: PhoneLook.font; font.pixelSize: root.theme.fs(16); font.weight: root.strong ? Font.DemiBold : Font.Normal }
        Text { visible: text !== ""; width: parent.width; elide: Text.ElideRight; text: root.detail; color: root.tones.second
               font.family: PhoneLook.font; font.pixelSize: root.theme.fs(13) }
    }
    MouseArea { id: area; anchors.fill: parent; onClicked: root.tapped(); pressAndHoldInterval: 450; onPressAndHold: root.held() }
}
