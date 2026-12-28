import QtQuick
import "../"
import "../services"

// The bottom edge for someone who would rather press than swipe (Settings,
// Touch and gestures): five buttons, each always in its own place. One that
// can do nothing here is dimmed and stays where it is.
Item {
    id: root

    readonly property ThemeSet theme: Phone.theme

    Rectangle { anchors.fill: parent; color: Theme.surfaceBase }
    // What is under it gets none of its touches.
    MouseArea { anchors.fill: parent }

    component Nav: TouchButton {
        id: nav
        property string sign: ""
        property string word: ""
        width: row.width / 5; height: row.height
        radius: root.theme.px(PhoneLook.corner.bubble)
        name: nav.word
        onPressedChanged: MobileState.pressing = nav.pressed && MobileState.stageUp
        Column {
            anchors.centerIn: parent
            spacing: root.theme.px(1)
            Text { anchors.horizontalCenter: parent.horizontalCenter; text: nav.sign; color: Theme.textPrimary
                   font.family: Theme.fontIcon; font.pixelSize: root.theme.fs(24) }
            Text { anchors.horizontalCenter: parent.horizontalCenter; text: nav.word; color: Theme.textPrimary
                   font.family: PhoneLook.font; font.pixelSize: root.theme.fs(PhoneLook.text.label); font.weight: Font.DemiBold }
        }
    }

    Row {
        id: row
        anchors { fill: parent; leftMargin: root.theme.px(10); rightMargin: root.theme.px(10); topMargin: root.theme.px(4); bottomMargin: root.theme.px(6) }
        Nav { sign: "󰁍"; word: "Back"; enabled: MobileState.canGoBack || MobileState.view === "app"; onTapped: MobileState.back() }
        Nav { sign: "󰋜"; word: "Home"; onTapped: MobileState.goHome() }
        Nav { sign: "󰕬"; word: "Apps"; name: "Open apps"; enabled: MobileState.recents.length > 0; onTapped: MobileState.toggleSwitcher() }
        Nav { sign: "󰘮"; word: "Controls"; name: MobileState.shadeOpen ? "Close controls" : "Controls"; onTapped: MobileState.toggleShade() }
        Nav {
            sign: OskService.open ? "󰅀" : "󰌌"; word: "Keys"
            name: OskService.open ? "Hide keyboard" : "Show keyboard"
            // A panel over the app has the screen, not its fields.
            enabled: OskService.ready && (OskService.open || MobileState.view === "app" && MobileState.shade === 0 && MobileState.sheet === "")
            onTapped: OskService.toggle()
        }
    }
}
