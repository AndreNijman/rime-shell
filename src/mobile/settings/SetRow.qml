import QtQuick
import "../"
import "../../"

// One line of a page: what it is, what is true of it, and on the right either
// nothing, an arrow, or whatever is put in it.
Item {
    id: root
    readonly property ThemeSet theme: Phone.theme
    property string glyph: ""
    property string label: ""
    property string detail: ""
    property bool tile: false           // the glyph on a coloured tile (the list)
    property bool tappable: true
    property bool arrow: false
    property bool strong: false
    property color detailInk: Theme.textSecondary
    property alias pressing: area.pressed
    default property alias side: slot.data
    signal tapped()
    signal held()

    width: parent ? parent.width : 0
    height: Math.max(root.theme.px(root.tile ? 68 : 60), words.implicitHeight + root.theme.px(20))
    opacity: root.enabled ? 1 : 0.4

    Accessible.role: root.tappable ? Accessible.Button : Accessible.StaticText
    Accessible.name: root.label + (root.detail !== "" ? ", " + root.detail : "")
    Accessible.onPressAction: if (root.tappable) root.tapped()

    Rectangle {
        anchors { fill: parent; leftMargin: root.theme.px(6); rightMargin: root.theme.px(6) }
        radius: root.theme.px(18); color: Theme.textPrimary; opacity: root.tappable && area.pressed ? 0.1 : 0
    }
    Rectangle {
        id: icon
        readonly property real size: root.theme.px(root.tile ? 44 : 24)
        anchors { left: parent.left; leftMargin: root.theme.px(root.tile ? 20 : 18); verticalCenter: parent.verticalCenter }
        visible: root.glyph !== ""
        width: size; height: size; radius: root.theme.px(14)
        color: root.tile ? Theme.surfaceHigh : "transparent"
        Text {
            anchors.centerIn: parent
            text: root.glyph; color: root.tile || root.strong ? Theme.accentText : Theme.textPrimary
            font.family: Theme.fontIcon; font.pixelSize: root.theme.fs(22)
        }
    }
    Column {
        id: words
        anchors { left: root.glyph !== "" ? icon.right : parent.left; leftMargin: root.theme.px(root.glyph !== "" ? 16 : 18)
                  right: slot.left; rightMargin: root.theme.px(10); verticalCenter: parent.verticalCenter }
        spacing: root.theme.px(2)
        Text {
            width: parent.width; wrapMode: Text.Wrap; maximumLineCount: 2; elide: Text.ElideRight
            text: root.label; textFormat: Text.PlainText; color: root.strong ? Theme.accentText : Theme.textPrimary
            font.family: PhoneLook.font; font.pixelSize: root.theme.fs(root.tile ? 17 : 16); font.weight: root.tile || root.strong ? Font.DemiBold : Font.Normal
        }
        Text {
            visible: root.detail !== ""
            width: parent.width; wrapMode: Text.Wrap
            text: root.detail; textFormat: Text.PlainText; color: root.detailInk
            font.family: PhoneLook.font; font.pixelSize: root.theme.fs(13)
        }
    }
    MouseArea {
        id: area
        anchors.fill: parent; enabled: root.tappable
        onClicked: root.tapped()
        pressAndHoldInterval: 450; onPressAndHold: root.held()
    }
    Item {
        id: slot
        anchors { right: parent.right; rightMargin: root.theme.px(16); verticalCenter: parent.verticalCenter }
        width: childrenRect.width; height: childrenRect.height
        Text {
            text: root.arrow ? "󰅂" : ""; color: Theme.textSecondary; font.family: Theme.fontIcon; font.pixelSize: root.theme.fs(20)
        }
    }
}
