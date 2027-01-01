import QtQuick
import "../"
import "../../"
import "../../components/controls"

// One line of a list: a picture on a tile, a name, what there is to say about
// it, and at its end its own buttons (`tail`). Its children come under the line
// while it is `open`: a password to type, a question to answer. The line grows
// at once; the lines below slide (PanelList.qml) and the body follows.
BarPart {
    id: root
    property string icon: ""
    property var    art: null
    property string picture: ""          // an image in place of the icon (an app's); the icon shows if it fails
    property bool   bare: false          // no tile behind it; a picture fills its place
    property string label: ""
    property string sub: ""
    property bool   warns: false         // `sub` says something went wrong
    property bool   on: false            // the one in use
    property bool   busy: false
    property bool   open: false
    property bool   act: true            // the line itself can be pressed
    property string spoken: root.label + (root.sub !== "" ? ", " + root.sub : "")
    property alias  tail: tail.data
    default property alias below: under.data
    signal activated()
    signal dismissed()                   // Escape while it is open

    function focusIt() { main.forceActiveFocus(Qt.OtherFocusReason) }

    readonly property real line: root.theme.px(48)
    implicitHeight: root.line + (root.open ? under.implicitHeight + root.theme.px(10) : 0)
    height: implicitHeight

    Keys.onEscapePressed: function (event) {
        event.accepted = root.open
        if (root.open) { root.dismissed(); root.focusIt() }
    }

    // A line that joins a list already on screen fades in where it stands.
    Component.onCompleted: if (root._panel && root._panel.shown && root._panel.clock >= 90) fresh.start()
    NumberAnimation { id: fresh; target: all; property: "opacity"; from: 0; to: 1; duration: Motion.fadeIn }

    HoverHandler { id: over }
    Item {
        id: all
        anchors.fill: parent
        Rectangle {
            anchors.fill: parent; radius: Math.max(0, root.theme.cornerRadius - root.theme.px(4))
            color: Theme.surfaceRaised
            opacity: root.on || root.open || over.hovered && root.act ? 1 : 0
            Behavior on opacity { MotionFade { role: "hover" } }
        }
        RimePressable {
            id: main
            objectName: "row:" + root.label
            width: tail.visible ? tail.x - root.theme.px(4) : parent.width
            height: root.line
            radius: Math.max(0, root.theme.cornerRadius - root.theme.px(4))
            interactive: root.act
            opacity: 1
            pressedScale: Motion.reduced ? 1 : 0.985
            Accessible.role: root.act ? Accessible.Button : Accessible.ListItem
            Accessible.name: root.spoken
            onActivated: root.activated()
            Rectangle {
                id: chip
                x: root.theme.px(9); anchors.verticalCenter: parent.verticalCenter
                width: root.theme.px(32); height: width; radius: root.theme.px(10)
                readonly property bool pictured: image.status === Image.Ready
                color: root.bare && (chip.pictured || !root.on) ? "transparent" : root.on ? Theme.active : Theme.surfaceHigh
                Behavior on color { MotionColor { role: "state" } }
                BarIcon {
                    anchors.centerIn: parent
                    size: root.theme.px(18)
                    visible: !root.busy && !chip.pictured
                    name: root.icon
                    Binding on art { when: root.art !== null; value: root.art }
                    color: root.on ? Theme.onAccent : Theme.textSecondary
                }
                Image {
                    id: image
                    anchors.centerIn: parent
                    width: root.bare ? chip.width : root.theme.px(20); height: width
                    source: root.picture
                    sourceSize: Qt.size(Math.ceil(width * Screen.devicePixelRatio), Math.ceil(height * Screen.devicePixelRatio))
                    fillMode: Image.PreserveAspectFit
                    asynchronous: true
                    visible: chip.pictured && !root.busy
                }
                PanelBusy { anchors.centerIn: parent; running: root.busy; color: root.on ? Theme.onAccent : Theme.textSecondary }
            }
            Column {
                anchors { left: chip.right; leftMargin: root.theme.px(11); right: parent.right; rightMargin: root.theme.px(4); verticalCenter: parent.verticalCenter }
                BarText { width: parent.width; k: root.k; text: root.label; textFormat: Text.PlainText; font.weight: Font.DemiBold; color: Theme.textPrimary; elide: Text.ElideRight }
                BarText {
                    width: parent.width; k: root.k; visible: root.sub !== ""; text: root.sub; textFormat: Text.PlainText
                    font.pixelSize: root.theme.fs(12); font.weight: Font.Normal; elide: Text.ElideRight
                    color: root.warns ? Theme.danger : Theme.textSecondary
                }
            }
            RimeFocusRing { target: main }
        }
        Row {
            id: tail
            anchors { right: parent.right; rightMargin: root.theme.px(9) }
            height: root.line
            spacing: root.theme.px(4)
            visible: children.length > 0
        }
        Column {
            id: under
            x: root.theme.px(9); y: root.line
            width: parent.width - 2 * x
            spacing: root.theme.px(8)
            visible: root.open
            onVisibleChanged: if (visible) unfold.restart()
            NumberAnimation { id: unfold; target: under; property: "opacity"; from: 0; to: 1; duration: Motion.fadeIn }
        }
    }
}
