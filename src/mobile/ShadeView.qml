import QtQuick
import Quickshell
import "../"
import "../components"
import "../services"

// Notifications and quick settings, over whatever is in front. What is pressed
// is at the bottom, where a thumb is; what is read is above it.
Item {
    id: root

    readonly property ThemeSet theme: Phone.theme
    readonly property real open: MobileState.shade
    visible: root.open > 0

    // Measured only while it is looked at.
    ServiceRef { service: PowerProfileService; active: root.visible }

    Rectangle { anchors.fill: parent; color: Theme.background; opacity: 0.6 * root.open
        MouseArea { anchors.fill: parent; onClicked: MobileState.setShade(false) } }

    Item {
        width: parent.width; height: parent.height
        y: (root.open - 1) * height
        Rectangle { anchors.fill: parent; color: Theme.surfaceBase; MouseArea { anchors.fill: parent } }

        StatusRow { width: parent.width }
        ShadePull { width: parent.width; height: head.y + head.height }
        Text {
            id: head
            x: Phone.edge; y: Phone.statusHeight; height: root.theme.px(52)
            verticalAlignment: Text.AlignVCenter
            text: Time.format("ddd, d MMMM"); color: Theme.textPrimary
            font.family: Theme.fontUi; font.pixelSize: root.theme.fs(22); font.weight: Font.DemiBold
        }

        // The newest at the bottom, nearest the thumb.
        ListView {
            id: notes
            anchors { top: head.bottom; bottom: controls.top; bottomMargin: root.theme.px(8); left: parent.left; right: parent.right
                      leftMargin: Phone.edge; rightMargin: Phone.edge }
            clip: true
            verticalLayoutDirection: ListView.BottomToTop
            spacing: root.theme.px(10)
            model: ScriptModel { values: NotificationService.list }
            delegate: NotificationCard { required property var modelData; notification: modelData; width: notes.width }
            boundsBehavior: Flickable.DragOverBounds
            // Pushed on past its newest, the whole shade goes up.
            onDragEnded: if (contentY - (originY + contentHeight - height) > root.theme.px(56)) MobileState.setShade(false)
        }
        Text {
            visible: NotificationService.count === 0
            anchors.centerIn: notes
            text: "No notifications"; color: Theme.textTertiary
            font.family: Theme.fontUi; font.pixelSize: root.theme.fs(14)
        }

        Column {
            id: controls
            anchors { bottom: grip.top; left: parent.left; right: parent.right; leftMargin: Phone.edge; rightMargin: Phone.edge }
            spacing: root.theme.px(12)

            Item {
                width: parent.width; height: Phone.touch
                TouchButton {
                    visible: NotificationService.count > 0
                    label: "Clear all"; ink: Theme.accentText
                    onTapped: NotificationService.dismissAll()
                }
                TouchButton {
                    anchors.right: parent.right
                    glyph: "󰐥"; name: "Power"; fill: Theme.surfaceHigh
                    onTapped: MobileState.openSheet("power")
                }
            }
            TouchSlider {
                width: parent.width
                visible: BrightnessService.available
                glyph: "󰃠"; name: "Brightness"
                value: BrightnessService.value
                floor: 0.02             // a black screen cannot be turned back up
                onMoved: v => BrightnessService.set(v)
            }
            TouchSlider {
                width: parent.width
                visible: MobileVolume.ready
                glyph: MobileVolume.glyph; name: "Volume"
                value: MobileVolume.value
                onMoved: v => MobileVolume.set(v)
                onGlyphTapped: MobileVolume.toggleMute()
            }

            Grid {
                id: tiles
                width: parent.width
                columns: 2
                spacing: root.theme.px(10)
                readonly property real w: (width - spacing) / 2

                QuickTile {
                    width: tiles.w; more: "wifi"; enabled: Radios.wifi !== null
                    glyph: on ? "󰤨" : "󰤭"; label: "Wi-Fi"; on: Radios.wifiOn
                    detail: Radios.wifi === null ? "No Wi-Fi device" : !on ? "Off" : Radios.network ? Radios.network.name : "Not connected"
                    onToggled: Radios.toggleWifi()
                }
                QuickTile {
                    width: tiles.w; more: "bluetooth"; enabled: Radios.bluetooth !== null
                    glyph: on ? "󰂯" : "󰂲"; label: "Bluetooth"; on: Radios.bluetoothOn
                    detail: Radios.bluetooth === null ? "No Bluetooth device" : !on ? "Off" : Radios.headset ? Radios.headset.name : "On"
                    onToggled: Radios.toggleBluetooth()
                }
                QuickTile {
                    width: tiles.w; glyph: "󰀝"; label: "Airplane mode"; on: ShellState.airplane
                    onToggled: Radios.toggleAirplane()
                }
                QuickTile {
                    width: tiles.w; glyph: on ? "󰂛" : "󰂚"; label: "Do not disturb"; on: ShellState.dnd
                    onToggled: ShellState.dnd = !ShellState.dnd
                }
                QuickTile {
                    width: tiles.w; glyph: "󰔎"; label: "Dark theme"; on: WallpaperService.mode === "dark"
                    onToggled: WallpaperService.setMode(on ? "light" : "dark")
                }
                QuickTile {
                    width: tiles.w; glyph: "󰖔"; label: "Night light"; on: CompositorService.nightLightActive
                    enabled: CompositorService.nightLightSupported
                    detail: CompositorService.nightLightError !== "" ? "Not available" : ""
                    onToggled: CompositorService.setNightLight(!on)
                }
                QuickTile {
                    width: tiles.w; glyph: "󰌪"; label: "Battery saver"; on: PowerProfileService.current === "power-saver"
                    onToggled: PowerProfileService.setProfile(on ? "balanced" : "power-saver")
                }
                QuickTile {
                    width: tiles.w; glyph: "󰅶"; label: "Keep awake"; on: ShellState.caffeine
                    onToggled: ShellState.caffeine = !ShellState.caffeine
                }
            }
        }

        // The lower edge pushes it back up.
        Item {
            id: grip
            anchors { bottom: parent.bottom; bottomMargin: Phone.navHeight; left: parent.left; right: parent.right }
            height: root.theme.px(36)
            Rectangle {
                anchors.centerIn: parent
                width: root.theme.px(36); height: root.theme.px(4); radius: height / 2; color: Theme.outlineStrong
            }
            ShadePull { anchors.fill: parent }
        }
    }
}
