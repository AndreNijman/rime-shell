import QtQuick
import "../../"
import "../../mobile"

// A page of an app: the way back at the top, its name in large letters, what
// it holds, and what is pressed most along the bottom, where a thumb is. As it
// scrolls the name goes small, beside the way back. A `fixed` page fills its
// middle itself and has the small name from the start; a page that is one long
// list gives it as `list`, with a PageTitle for its header. Words keep `side`
// from its edges, and cards reach out past them. What goes on below fades out
// under what floats at the bottom.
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
    // How much of what scrolls is above what floats at the bottom.
    readonly property real seen: foot.height > 0 ? foot.y : root.height
    // The page in front, and the app in front of the person.
    property bool shown: false
    signal back()
    // Whether a point of the page is on its way back.
    function onBack(x, y) { return backButton.visible && x >= backButton.x && x < backButton.x + backButton.width && y >= backButton.y && y < backButton.y + backButton.height }

    readonly property int side: root.theme.px(PhoneLook.inset)
    // How much of the page the strip at the top covers.
    readonly property int strip: root.theme.px(62)
    readonly property Flickable _moves: root.list || view
    readonly property real _gone: root._moves.contentY - root._moves.originY
    readonly property real _small: root.fixed ? 1 : Math.max(0, Math.min(1, (root._under - root.theme.px(!root.large ? 60 : root.backable ? 50 : 28)) / root.theme.px(26)))
    // How far what is under the strip has gone: a picture goes first.
    // A picture is at the very top, and not this page's colour.
    readonly property bool coloured: root.bleed > 0 && root._under <= 0
    readonly property real _under: root._gone - Math.max(0, root.bleed - root.strip)

    Rectangle { anchors.fill: parent; color: PhoneLook.page }
    Flickable {
        id: view
        visible: !root.fixed && root.list === null
        anchors { top: parent.top; bottom: parent.bottom; left: parent.left; right: parent.right }
        clip: true
        contentWidth: width
        contentHeight: Math.max(height, column.y + column.implicitHeight + (foot.height > 0 ? parent.height - foot.y : 0) + root.theme.px(PhoneLook.pad))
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

    Rectangle {
        visible: view.visible && foot.height > 0 && !view.atYEnd
        anchors { bottom: view.bottom; left: parent.left; right: parent.right }
        height: root.height - foot.y + root.theme.px(PhoneLook.section)
        gradient: Gradient { GradientStop { position: 0; color: Qt.alpha(PhoneLook.page, 0) } GradientStop { position: 0.5; color: PhoneLook.page } GradientStop { position: 1; color: PhoneLook.page } }
    }

    // What has scrolled goes under this.
    Item {
        width: parent.width; height: root.strip; visible: !root.bare
        Rectangle { width: parent.width; height: root.theme.px(52); color: PhoneLook.page; opacity: root._under > 0 || root.fixed ? 1 : 0 }
        Rectangle {
            visible: !root.fixed && root._under > 0
            y: root.theme.px(52); width: parent.width; height: parent.height - y
            gradient: Gradient { GradientStop { position: 0; color: PhoneLook.page } GradientStop { position: 1; color: Qt.alpha(PhoneLook.page, 0) } }
        }
        Column {
            opacity: root._small
            visible: opacity > 0
            anchors.horizontalCenter: parent.horizontalCenter
            y: backButton.y + (backButton.height - height) / 2
            width: parent.width - 2 * (backButton.x + backButton.width + root.theme.px(10))
            Line { width: parent.width; horizontalAlignment: Text.AlignHCenter; text: root.title; elide: Text.ElideRight; wrapMode: Text.NoWrap }
            Line { width: parent.width; horizontalAlignment: Text.AlignHCenter; visible: root.fixed && text !== ""; text: root.subtitle; size: PhoneLook.text.label; quiet: true; elide: Text.ElideRight; wrapMode: Text.NoWrap }
        }
    }

    PillButton {
        id: backButton
        visible: root.backable && !root.bare
        x: root.theme.px(PhoneLook.edge); y: root.theme.px(PhoneLook.tight); width: height; height: root.theme.px(52); outlined: true
        // Over a picture, or over what has scrolled under it.
        fill: PhoneLook.page
        glyph: "back"; name: "Back"
        onTapped: root.back()
    }

    // What the last thing pressed came to, when it needs saying: a card over the
    // top of the page.
    Rectangle {
        id: notice
        // Beside the way back, which it must not take the taps of.
        x: backButton.visible ? backButton.x + backButton.width + root.theme.px(PhoneLook.tight) : root.theme.px(PhoneLook.edge)
        y: root.theme.px(PhoneLook.tight); width: parent.width - x - root.theme.px(PhoneLook.edge)
        height: words.height + 2 * root.theme.px(PhoneLook.pad); radius: root.theme.px(PhoneLook.corner.note)
        color: PhoneLook.pageHigh
        visible: opacity > 0; opacity: 0
        Behavior on opacity { NumberAnimation { duration: Motion.fadeIn } }
        Line {
            id: words
            x: root.theme.px(PhoneLook.pad); y: x; width: parent.width - 2 * x
        }
        Timer { id: hide; onTriggered: notice.opacity = 0 }
        MouseArea { anchors.fill: parent; onClicked: notice.opacity = 0 }
        Accessible.role: Accessible.AlertMessage; Accessible.name: words.text
    }
    readonly property alias noticed: notice.opacity     // for what would show from under it
    function say(text, bad) {
        if (!text) return
        words.text = text
        notice.opacity = 1
        hide.interval = 2500 + text.length * 45; hide.restart()
    }
    // The usual end of an `ask`: say how it went.
    function told(ok, message) { root.say(message, !ok) }

    Item {
        id: foot
        x: root.theme.px(PhoneLook.edge); width: parent.width - 2 * x; height: tools.height
        anchors { bottom: parent.bottom; bottomMargin: root.spare > 0 ? root.spare : root.theme.px(PhoneLook.tight) }
        Row { id: tools; width: parent.width; spacing: root.theme.px(PhoneLook.gap) }
    }
}
