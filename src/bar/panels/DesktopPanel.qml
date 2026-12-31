import QtQuick
import "../"
import "../../"
import "../../components/controls"
import "../../services"

// The desktop's menu, where the pointer is. What it offers and does is
// services/DesktopMenuService.qml, as in the classic menu.
BarPanel {
    id: root
    panelWidth: root.theme.px(240)
    gap: 0
    focusItem: menu

    function run(action) {
        Popups.closeAll()
        // Logging out closes every app: ask, as the Rime menu does.
        if (action === "logout")
            Popups.showConfirm("Log Out?", "You will be logged out of your session. Save your work before continuing.", "Log Out", "logout")
        else DesktopMenuService.run(action)
    }
    // Nothing is lit when it opens under the pointer. The arrows go round and
    // over the lines; pointer and keyboard move the one highlight.
    function move(d) {
        const all = root.targets()
        if (!all.length) return
        const at = all.findIndex(r => r.activeFocus)
        all[at < 0 ? (d > 0 ? 0 : all.length - 1) : (at + d + all.length) % all.length].forceActiveFocus(Qt.TabFocusReason)
    }

    Item {
        id: menu
        width: root.contentWidth; height: list.height
        Accessible.role: Accessible.PopupMenu
        Accessible.name: root.title
        Keys.onPressed: function (event) {
            InputModality.key(event)
            const all = root.targets()
            if (event.key === Qt.Key_Down) root.move(1)
            else if (event.key === Qt.Key_Up) root.move(-1)
            else if (event.key === Qt.Key_Home) all[0].forceActiveFocus(Qt.TabFocusReason)
            else if (event.key === Qt.Key_End) all[all.length - 1].forceActiveFocus(Qt.TabFocusReason)
            else return
            event.accepted = true
        }

        Column {
            id: list
            width: parent.width
            Repeater {
                model: DesktopMenuService.entries
                delegate: BarPart {
                    id: part
                    required property var modelData
                    width: list.width
                    height: part.modelData.separator ? root.theme.px(9) : root.theme.px(36)

                    Rectangle {
                        visible: part.modelData.separator
                        anchors.centerIn: parent
                        width: parent.width - root.theme.px(20); height: 1
                        color: Theme.hairline
                    }
                    RimePressable {
                        id: row
                        visible: !part.modelData.separator
                        objectName: "menu:" + (part.modelData.action || "")
                        anchors.fill: parent
                        radius: root.theme.px(10)
                        pressedScale: 1
                        Accessible.role: Accessible.MenuItem
                        Accessible.name: part.modelData.label || ""
                        onHoveredChanged: if (row.hovered) row.forceActiveFocus(Qt.MouseFocusReason); else if (row.activeFocus && !row.focusVisible) menu.forceActiveFocus()
                        onActivated: root.run(part.modelData.action)

                        Rectangle { anchors.fill: parent; radius: row.radius; color: Theme.surfaceHigh; visible: row.activeFocus }
                        BarIcon {
                            id: icon
                            x: root.theme.px(12); anchors.verticalCenter: parent.verticalCenter
                            size: root.theme.px(17); name: part.modelData.icon || ""
                            color: row.activeFocus ? Theme.textPrimary : Theme.textSecondary
                        }
                        BarText {
                            anchors { left: icon.right; leftMargin: root.theme.px(12); right: parent.right; rightMargin: root.theme.px(10); verticalCenter: parent.verticalCenter }
                            k: root.k; text: part.modelData.label || ""
                            color: Theme.textPrimary; elide: Text.ElideRight
                        }
                    }
                }
            }
        }
    }
}
