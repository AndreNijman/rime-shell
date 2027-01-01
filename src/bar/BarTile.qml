import QtQuick
import "../"
import "../components/controls"

// One switch of the quick settings: the tile stays black, its icon's chip
// takes the accent when it is on. `more` puts a button beside it that leads to
// the panel or page with the rest.
BarPart {
    id: root
    property string icon: ""
    property var    art: null
    property string label: ""
    property string sub: ""
    property bool   on: false
    property bool   more: false
    signal toggled()
    signal opened()

    implicitHeight: root.theme.px(56)
    height: implicitHeight

    Rectangle {
        anchors.fill: parent; radius: Math.max(0, root.theme.cornerRadius - root.theme.px(4))
        color: hover.hovered ? Theme.surfaceOverlay : Theme.surfaceRaised
        Behavior on color { MotionColor { role: "hover" } }
    }
    HoverHandler { id: hover }

    RimePressable {
        id: main
        objectName: "tile:" + root.label
        anchors { fill: parent; rightMargin: root.more ? root.theme.px(38) : 0 }
        radius: Math.max(0, root.theme.cornerRadius - root.theme.px(4))
        pressedScale: Motion.reduced ? 1 : 0.97
        Accessible.name: root.label + (root.sub !== "" ? ", " + root.sub : "")
        Accessible.checkable: true
        Accessible.checked: root.on
        onActivated: root.toggled()

        Rectangle {
            id: chip
            x: root.theme.px(12); anchors.verticalCenter: parent.verticalCenter
            width: root.theme.px(32); height: width; radius: root.theme.px(10)
            color: root.on ? Theme.active : Theme.surfaceHigh
            Behavior on color { MotionColor { role: "state" } }
            BarIcon {
                anchors.centerIn: parent
                size: root.theme.px(18)
                name: root.icon
                Binding on art { when: root.art !== null; value: root.art }
                color: root.on ? Theme.onAccent : Theme.textSecondary
            }
        }
        Column {
            anchors { left: chip.right; leftMargin: root.theme.px(11); right: parent.right; rightMargin: root.theme.px(4); verticalCenter: parent.verticalCenter }
            BarText { width: parent.width; k: root.k; text: root.label; font.weight: Font.DemiBold; color: Theme.textPrimary; elide: Text.ElideRight }
            BarText { width: parent.width; k: root.k; visible: root.sub !== ""; text: root.sub; font.pixelSize: root.theme.fs(12); font.weight: Font.Normal; color: Theme.textSecondary; elide: Text.ElideRight }
        }
        RimeFocusRing { target: main }
    }
    BarGlyphButton {
        visible: root.more
        anchors { right: parent.right; rightMargin: root.theme.px(6); verticalCenter: parent.verticalCenter }
        icon: "forward"; iconSize: root.theme.px(15)
        label: "More about " + root.label
        onActivated: root.opened()
    }
}
