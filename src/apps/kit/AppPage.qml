import QtQuick
import "../../"
import "../../mobile"

// A page of an app: the way back at the top, its name in large letters, what
// it holds, and what is pressed most along the bottom, where a thumb is. As it
// scrolls the name goes small, beside the way back. A `fixed` page fills its
// middle itself and has the small name from the start; a page that is one long
// list gives it as `list`, with a PageTitle for its header. What a page holds
// sits straight on it, `side` from its edges.
Item {
    id: root
    readonly property ThemeSet theme: Phone.theme
    property string title: ""
    property string subtitle: ""
    property bool backable: true
    property bool large: true           // the large name, at the top of what scrolls
    property bool fixed: false
    property Flickable list: null
    property bool bare: false           // no name and no way back, for a moment
    property int gap: 0                 // rows and headings bring their own space
    property real bleed: 0              // the height of the picture it starts with, from edge to edge
    property real spare: 0              // kept free at the bottom, for an app's tabs
    default property alias content: column.data
    property alias bar: tools.data
    property alias middle: middle.data
    readonly property alias view: view
    // The page in front, and the app in front of the person.
    property bool shown: false
    signal back()

    readonly property int side: root.theme.px(PhoneLook.margin)
    // How much of the page the strip at the top covers.
    readonly property int strip: root.theme.px(58)
    readonly property Flickable _moves: root.list || view
    readonly property real _gone: root._moves.contentY - root._moves.originY
    readonly property real _small: root.fixed ? 1 : Math.max(0, Math.min(1, (root._under - root.theme.px(!root.large ? 60 : root.backable ? 44 : 22)) / root.theme.px(26)))
    // How far what is under the strip has gone: a picture goes first.
    readonly property real _under: root._gone - Math.max(0, root.bleed - root.strip)

    Rectangle { anchors.fill: parent; color: PhoneLook.page }
    Flickable {
        id: view
        visible: !root.fixed && root.list === null
        anchors { top: parent.top; bottom: middle.bottom; left: parent.left; right: parent.right }
        clip: true
        contentWidth: width
        contentHeight: Math.max(height, column.y + column.implicitHeight + root.theme.px(18))
        boundsBehavior: Flickable.StopAtBounds
        interactive: contentHeight > height
        PageTitle { id: name; page: root; x: root.side; width: view.width - 2 * root.side }
        Column {
            id: column
            x: root.side; width: view.width - 2 * root.side
            y: name.height
            spacing: root.gap
        }
    }
    Item {
        id: middle
        anchors { top: parent.top; topMargin: root.fixed && !root.bare ? root.strip + root.theme.px(4) : 0; left: parent.left; right: parent.right
                  bottom: foot.top; bottomMargin: foot.height > 0 ? root.theme.px(12) : 0 }
    }

    // What goes on below ends softly over what is pressed, not through a line of words.
    Rectangle {
        visible: view.visible && foot.height > 0 && !view.atYEnd
        anchors { bottom: view.bottom; left: parent.left; right: parent.right }
        height: root.theme.px(16)
        gradient: Gradient { GradientStop { position: 0; color: Qt.alpha(PhoneLook.page, 0) } GradientStop { position: 1; color: PhoneLook.page } }
    }

    // What has scrolled goes under this.
    Item {
        width: parent.width; height: root.strip; visible: !root.bare
        Rectangle { width: parent.width; height: root.theme.px(48); color: PhoneLook.page; opacity: root._under > 0 || root.fixed ? 1 : 0 }
        Rectangle {
            visible: !root.fixed && root._under > 0
            y: root.theme.px(48); width: parent.width; height: parent.height - y
            gradient: Gradient { GradientStop { position: 0; color: PhoneLook.page } GradientStop { position: 1; color: Qt.alpha(PhoneLook.page, 0) } }
        }
        Column {
            opacity: root._small
            visible: opacity > 0
            anchors.horizontalCenter: parent.horizontalCenter
            y: backButton.y + (backButton.height - height) / 2
            width: parent.width - 2 * (backButton.x + backButton.width + root.theme.px(10))
            Line { width: parent.width; horizontalAlignment: Text.AlignHCenter; text: root.title; size: 17.5; strong: true; elide: Text.ElideRight; wrapMode: Text.NoWrap }
            Line { width: parent.width; horizontalAlignment: Text.AlignHCenter; visible: root.fixed && text !== ""; text: root.subtitle; size: PhoneLook.text.label; quiet: true; elide: Text.ElideRight; wrapMode: Text.NoWrap }
        }
    }

    // What the last thing pressed came to, when it needs saying: a block across
    // the top, over the whole of the page's name.
    Rectangle {
        id: notice
        property bool bad: false
        readonly property real over: root.fixed || root.bare ? 0 : name.height - Math.max(0, root._gone)
        readonly property bool tall: over > root.strip
        width: parent.width
        height: Math.max(root.strip, over, (tall && backButton.visible ? root.theme.px(48) : root.theme.px(16)) + words.height + root.theme.px(16))
        color: PhoneLook.pageRaised
        visible: opacity > 0; opacity: 0
        Behavior on opacity { NumberAnimation { duration: Motion.fadeIn } }
        Line {
            id: words
            y: notice.tall ? parent.height - height - root.theme.px(16) : (parent.height - height) / 2
            x: backButton.visible && !notice.tall ? backButton.x + backButton.width + root.theme.px(6) : root.side; width: parent.width - x - root.side
            color: notice.bad ? PhoneLook.appAccent : PhoneLook.pageInk
        }
        Timer { id: hide; onTriggered: notice.opacity = 0 }
        MouseArea { anchors.fill: parent; onClicked: notice.opacity = 0 }
        Accessible.role: Accessible.AlertMessage; Accessible.name: words.text
    }
    PillButton {
        id: backButton
        visible: root.backable && !root.bare
        x: root.theme.px(2); y: root.theme.px(5); width: root.theme.px(48); plain: true
        glyph: "back"; name: "Back"; ink: PhoneLook.pageInk
        onTapped: root.back()
    }
    function say(text, bad) {
        if (!text) return
        notice.bad = !!bad; words.text = text
        notice.opacity = 1
        hide.interval = 2500 + text.length * 45; hide.restart()
    }
    // The usual end of an `ask`: say how it went.
    function told(ok, message) { root.say(message, !ok) }

    Item {
        id: foot
        x: root.theme.px(16); width: parent.width - 2 * x; height: tools.height
        anchors { bottom: parent.bottom; bottomMargin: root.spare > 0 ? root.spare : root.theme.px(8) }
        Row { id: tools; width: parent.width; spacing: root.theme.px(10) }
    }
}
