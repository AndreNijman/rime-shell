import QtQuick
import "../../"
import "../controls"

// A part of a page that opens and closes: a header that is one button, and the
// rows it holds. The new look only.
Column {
    id: root
    readonly property ThemeSet theme: ThemeSet { scale: Theme.factorForSize(Screen.width, Screen.height) }

    property string label:       ""
    property string description: ""
    property string art:         ""
    property string tone:        ""
    property Component lead:     null
    property bool   open:        false
    default property alias content: fold.content

    signal toggled(bool open)
    function toggle() { root.open = !root.open; root.toggled(root.open) }
    function flash() { head.glow() }
    function openNow() { if (!root.open) { fold.openNow(); root.open = true; root.toggled(true) } }

    width: parent ? parent.width : 0

    RimePressable {
        id: head
        function glow() { row.flash() }
        width: parent.width
        height: row.height
        radius: theme.px(14)
        pressedScale: 1
        Accessible.name: root.label
        Accessible.description: root.description + (root.open ? ". Open" : ". Closed")
        onActivated: root.toggle()

        CfgRow {
            id: row
            width: parent.width - theme.px(34)
            glowPast: theme.px(34)
            label: root.label
            description: root.description
            plainText: true
            art: root.art
            tone: root.tone
            lead: root.lead
        }
        Rectangle { visible: root.y > 1; width: parent.width; height: 1; color: SettingsLook.line }
        LookIcon {
            anchors { right: parent.right; verticalCenter: parent.verticalCenter }
            name: "chev"
            size: theme.px(18)
            color: head.hovered ? Theme.textPrimary : SettingsLook.dim
            rotation: root.open ? 180 : 0
            Behavior on rotation { MotionMove { role: "page" } }
        }
        RimeFocusRing { target: head; anchors.leftMargin: -theme.px(12); anchors.rightMargin: -theme.px(12) }
    }
    LookFold {
        id: fold
        open: root.open
        // The line between the header and the rows; CfgRow draws none for the
        // first of a list.
        Rectangle { width: parent.width; height: 1; color: SettingsLook.line }
    }
}
