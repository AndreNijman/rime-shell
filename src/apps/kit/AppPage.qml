import QtQuick
import "../../"
import "../../mobile"

// A page of the app: its name at the top, what it holds in the middle, and
// everything pressed often along the bottom, where a thumb is. A short page
// sits at the bottom too, against the bar.
Item {
    id: root
    readonly property ThemeSet theme: Phone.theme
    property string title: ""
    property string subtitle: ""
    property bool backable: true
    property bool fromTop: false        // a page read from its start
    property bool fixed: false          // no scrolling: the page fills the middle itself
    property int gap: root.theme.px(6)
    default property alias content: column.data
    property alias bar: tools.data
    property alias middle: middle.data
    readonly property alias view: view
    // The page in front, and the app in front of the person.
    property bool shown: false
    // With the keyboard up there is less room, and the name takes less of it.
    readonly property bool tight: root.height < root.theme.px(660)
    signal back()

    Column {
        id: header
        x: Phone.edge; y: root.theme.px(root.tight ? 8 : 14)
        width: parent.width - 2 * Phone.edge
        Line { width: parent.width; visible: text !== ""; text: root.title; size: root.tight ? 19 : 28; strong: true; elide: Text.ElideRight; wrapMode: Text.NoWrap; Accessible.role: Accessible.Heading; Accessible.name: text }
        Line { width: parent.width; visible: text !== "" && !root.tight; text: root.subtitle; size: 14; quiet: true; elide: Text.ElideRight; wrapMode: Text.NoWrap }
    }
    Flickable {
        id: view
        visible: !root.fixed
        anchors { top: header.bottom; topMargin: root.theme.px(10); bottom: foot.top; bottomMargin: root.theme.px(4); left: parent.left; right: parent.right }
        clip: true
        contentWidth: width
        contentHeight: Math.max(height, column.implicitHeight + 2 * root.theme.px(8))
        boundsBehavior: Flickable.StopAtBounds
        interactive: contentHeight > height
        Column {
            id: column
            x: Phone.edge; width: view.width - 2 * Phone.edge
            y: root.fromTop ? root.theme.px(8) : view.contentHeight - implicitHeight - root.theme.px(8)
            spacing: root.gap
        }
    }
    Item { id: middle; visible: root.fixed; anchors { top: header.bottom; topMargin: root.theme.px(10); bottom: foot.top; left: parent.left; right: parent.right } }

    // What the last thing pressed came to, when it needs saying.
    Rectangle {
        id: notice
        property bool bad: false
        anchors { top: header.bottom; topMargin: root.theme.px(12); horizontalCenter: parent.horizontalCenter }
        width: Math.min(parent.width - 2 * Phone.edge, words.implicitWidth + root.theme.px(40)); height: words.height + root.theme.px(24)
        radius: root.theme.px(22); color: Theme.surfaceSelected
        visible: opacity > 0; opacity: 0
        Behavior on opacity { NumberAnimation { duration: Motion.fadeIn } }
        Line {
            id: words
            anchors.centerIn: parent
            width: Math.min(implicitWidth, root.width - 2 * Phone.edge - root.theme.px(40))
            color: notice.bad ? Theme.danger : Theme.textPrimary
        }
        Timer { id: hide; onTriggered: notice.opacity = 0 }
        MouseArea { anchors.fill: parent; onClicked: notice.opacity = 0 }
        Accessible.role: Accessible.AlertMessage; Accessible.name: words.text
    }
    function say(text, bad) {
        if (!text) return
        notice.bad = !!bad; words.text = text
        notice.opacity = 1
        hide.interval = 2500 + text.length * 45; hide.restart()
    }
    // The usual end of an `ask`: say how it went.
    function told(ok, message) { root.say(message, !ok) }

    Row {
        id: foot
        x: root.theme.px(12)
        anchors { bottom: parent.bottom; bottomMargin: root.theme.px(12) }
        width: parent.width - 2 * x
        spacing: root.theme.px(8)
        TouchButton {
            id: backButton
            visible: root.backable
            anchors.bottom: parent.bottom
            width: root.theme.px(52); height: width
            glyph: "󰅁"; name: "Back"; fill: Theme.surfaceHigh; glyphSize: root.theme.fs(26)
            onTapped: root.back()
        }
        Row {
            id: tools
            spacing: root.theme.px(8)
            width: parent.width - (backButton.visible ? backButton.width + parent.spacing : 0)
            anchors.bottom: parent.bottom
        }
    }
}
