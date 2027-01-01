import QtQuick
import "../"
import "../components/controls"

// A level: its icon (a button where it can be muted), a line with a round
// thumb, and the figure. Arrows step it, Page Up and Down take larger steps.
Item {
    id: root
    readonly property ThemeSet theme: ThemeSet { scale: Theme.factorForSize(Screen.width, Screen.height) }
    property string label: ""
    property string icon: ""
    property var    art: null
    property real   value: 0             // 0..1
    property real   most: 1
    property bool   active: true         // there is something to set
    property bool   mutable: false
    property bool   muted: false
    signal moved(real value)
    signal muteToggled()

    implicitHeight: root.theme.px(32)
    height: implicitHeight

    BarGlyphButton {
        id: glyph
        interactive: root.mutable
        opacity: 1
        icon: root.icon; art: root.art
        label: (root.muted ? "Unmute " : "Mute ") + root.label.toLowerCase()
        onActivated: root.muteToggled()
    }
    Item {
        id: line
        objectName: "slider:" + root.label
        anchors { left: glyph.right; leftMargin: root.theme.px(12); right: figure.left; rightMargin: root.theme.px(12) }
        height: parent.height
        enabled: root.active
        activeFocusOnTab: root.active
        Accessible.role: Accessible.Slider
        Accessible.name: root.label
        Accessible.description: figure.text
        readonly property real thumb: root.theme.px(14)
        readonly property real share: Math.max(0, Math.min(1, root.muted ? 0 : root.value / root.most))
        function set(v) { root.moved(Math.max(0, Math.min(root.most, v))) }
        Keys.onPressed: function (event) {
            const by = { [Qt.Key_Right]: 0.05, [Qt.Key_Left]: -0.05, [Qt.Key_PageUp]: 0.2, [Qt.Key_PageDown]: -0.2 }[event.key]
            if (by !== undefined) line.set(root.value + by)
            else if (event.key === Qt.Key_Home) line.set(0)
            else if (event.key === Qt.Key_End) line.set(root.most)
            else return
            InputModality.key(event)
            event.accepted = true
        }
        SpringFollower {
            id: at
            role: "valueFollow"; epsilon: 0.001
            // Under the pointer it is the pointer; hidden, it is just there.
            live: !drag.pressed && line.visible && (line.Window.window ? line.Window.window.visible : false)
            target: line.share
        }
        Rectangle {
            id: track
            anchors { left: parent.left; right: parent.right; verticalCenter: parent.verticalCenter }
            height: root.theme.px(4); radius: height / 2
            color: Theme.surfaceSelected
            Rectangle { width: knob.x + knob.width / 2; height: parent.height; radius: height / 2; color: Theme.textPrimary; visible: root.active }
        }
        Rectangle {
            id: knob
            x: at.value * (line.width - width)
            anchors.verticalCenter: parent.verticalCenter
            width: line.thumb; height: width; radius: width / 2
            color: Theme.textPrimary
            visible: root.active
            scale: Motion.reduced ? 1 : drag.pressed || over.hovered ? 1.2 : 1
            Behavior on scale { NumberAnimation { duration: Motion.hover } }
        }
        Rectangle {
            anchors.fill: track; anchors.margins: -root.theme.px(7)
            radius: height / 2
            color: "transparent"; border.width: 2; border.color: Theme.accentText
            visible: line.activeFocus && InputModality.keyboard
        }
        HoverHandler { id: over; enabled: root.active; cursorShape: Qt.PointingHandCursor }
        MouseArea {
            id: drag
            anchors.fill: parent
            enabled: root.active
            preventStealing: true
            function to(x) { line.set((x - line.thumb / 2) / (line.width - line.thumb) * root.most) }
            onPressed: e => to(e.x)
            onPositionChanged: e => { if (pressed) to(e.x) }
        }
    }
    BarText {
        id: figure
        anchors { right: parent.right; verticalCenter: parent.verticalCenter }
        k: root.theme.scale
        width: root.theme.px(28)
        horizontalAlignment: Text.AlignRight
        text: root.active ? Math.round((root.muted ? 0 : root.value) * 100) : "-"
        font.weight: Font.DemiBold
        color: Theme.textPrimary
    }
}
