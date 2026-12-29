import QtQuick
import "../"

// A row in a sheet: an icon, a line, what is true of it, and a tap.
Item {
    id: root
    property var tones: PhoneLook.paper      // or PhoneLook.panel
    readonly property ThemeSet theme: Phone.theme
    readonly property bool flat: root.tones.flat === true       // on a card of a page: no symbol, a line above it
    property bool lined: root.flat && root.y > 0
    property string glyph: ""
    property string label: ""
    property string detail: ""
    property bool strong: false
    property real spare: 0              // kept free at the right, for a button put there
    property color ink: root.strong ? root.tones.strong : root.tones.ink
    height: root.theme.px(root.flat ? 72 : 58)
    signal tapped()
    signal held()

    Accessible.role: Accessible.Button
    Accessible.name: root.label + (root.detail !== "" ? ", " + root.detail : "")
    Accessible.onPressAction: root.tapped()

    Rectangle { visible: !root.flat; anchors.fill: parent; radius: root.theme.px(PhoneLook.corner.inner); color: root.tones.ink; opacity: area.pressed ? 0.1 : 0 }
    Rectangle { visible: root.flat && area.pressed; x: -root.theme.px(PhoneLook.pad - PhoneLook.tight); width: parent.width - 2 * x; height: parent.height; radius: root.theme.px(PhoneLook.corner.inner); color: PhoneLook.pageHigh }
    Rectangle { visible: root.lined && !area.pressed; width: parent.width; height: 1; color: PhoneLook.pageDivider }
    Text {
        id: icon
        visible: !root.flat
        anchors { left: parent.left; leftMargin: root.theme.px(8); verticalCenter: parent.verticalCenter }
        text: root.glyph; color: root.ink; font.family: Theme.fontIcon; font.pixelSize: root.theme.fs(22)
    }
    Column {
        anchors { left: parent.left; leftMargin: root.flat ? 0 : root.theme.px(48); right: parent.right; rightMargin: (root.flat ? 0 : root.theme.px(8)) + root.spare; verticalCenter: parent.verticalCenter }
        Text { width: parent.width; elide: Text.ElideRight; text: root.label; color: root.ink; textFormat: Text.PlainText
               font.family: PhoneLook.font; font.pixelSize: root.theme.fs(PhoneLook.text.row); font.weight: root.strong ? Font.DemiBold : root.flat ? 500 : Font.Normal }
        Text { visible: text !== ""; width: parent.width; elide: Text.ElideRight; text: root.detail; color: root.tones.second
               font.family: PhoneLook.font; font.pixelSize: root.theme.fs(root.flat ? PhoneLook.text.small : PhoneLook.text.label) }
    }
    MouseArea { id: area; anchors.fill: parent; onClicked: root.tapped(); pressAndHoldInterval: 450; onPressAndHold: root.held() }
}
