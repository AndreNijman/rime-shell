import QtQuick
import Quickshell.Services.SystemTray
import "../../components"
import "../../windows"
import "../../"
import "../../services/"

IconBtn {
    id: bell
    text: ShellState.dnd
          ? "󰂛"
          : NotificationService.count > 0 ? "󰂚" : "󰂜"
    // What the dot says, for a screen reader: the count of notifications that
    // arrived since the centre was last open (NotificationService.unread).
    label: "Notifications"
         + (ShellState.dnd ? ", do not disturb" : "")
         + (NotificationService.unread > 0 ? ", " + NotificationService.unread + " unread" : "")
    textColor: Popups.notificationsOpen ? Theme.accentText : Theme.iconDefault

    OpenPill { shown: Popups.notificationsOpen }

    // The unread mark: a dot on the bell's upper right while something
    // arrived that the centre has not shown yet. It was a glyph change alone
    // (outline bell to filled bell), which reads as nothing at the bar's size
    // and says nothing under Do Not Disturb, where the glyph is the DND bell.
    Rectangle {
        id: unreadDot
        objectName: "unreadDot"
        visible: NotificationService.unread > 0 && !Popups.notificationsOpen
        width: bell.theme.px(6); height: width; radius: width / 2
        color: Theme.active
        border.width: bell.theme.px(1)
        border.color: Theme.background
        x: bell.glyphItem.x + bell.glyphItem.width - width * 0.6
        y: bell.glyphItem.y + bell.glyphItem.height * 0.18 - height / 2
    }

    onClicked: {
        var next = !Popups.notificationsOpen
        Popups.closeAll()
        Popups.notificationsOpen = next
    }

    BarTooltip {
        target: bell
        text: KeybindService.hint("Notifications", "notification-toggle")
        shown: bell.hovered && !bell.pressed && !Popups.notificationsOpen
    }
}
