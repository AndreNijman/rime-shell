import QtQuick
import "../"
import "../components"
import "../services"

// Quick settings and notifications, pulled down over whatever is in front.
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
        Item {
            id: head
            anchors { left: parent.left; right: parent.right; leftMargin: Phone.edge; rightMargin: Phone.edge }
            y: Phone.statusHeight; height: root.theme.px(64)
            Text {
                anchors.verticalCenter: parent.verticalCenter
                text: Time.format("ddd, d MMMM"); color: Theme.textPrimary
                font.family: Theme.fontUi; font.pixelSize: root.theme.fs(22); font.weight: Font.DemiBold
            }
            TouchButton {
                anchors { right: parent.right; verticalCenter: parent.verticalCenter }
                glyph: "󰐥"; name: "Power"; fill: Theme.surfaceHigh
                onTapped: MobileState.openSheet("power")
            }
        }

        Flickable {
            id: flick
            anchors { top: head.bottom; bottom: grip.top; left: parent.left; right: parent.right }
            clip: true
            contentHeight: column.implicitHeight + root.theme.px(20)
            boundsBehavior: Flickable.DragOverBounds
            onDragEnded: if (contentY > Math.max(0, contentHeight - height) + root.theme.px(56)) MobileState.setShade(false)

            Column {
                id: column
                x: Phone.edge; width: parent.width - 2 * Phone.edge
                spacing: root.theme.px(12)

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

                Item {
                    width: parent.width; height: Phone.touch
                    visible: NotificationService.count > 0
                    Text {
                        anchors.verticalCenter: parent.verticalCenter
                        text: "Notifications"; color: Theme.textSecondary
                        font.family: Theme.fontUi; font.pixelSize: root.theme.fs(14); font.weight: Font.DemiBold
                    }
                    TouchButton {
                        anchors.right: parent.right
                        label: "Clear all"; ink: Theme.accentText
                        onTapped: NotificationService.dismissAll()
                    }
                }
                Repeater {
                    model: NotificationService.list
                    NotificationCard { required property var modelData; notification: modelData; width: column.width }
                }
                Text {
                    visible: NotificationService.count === 0
                    width: parent.width; topPadding: root.theme.px(28); horizontalAlignment: Text.AlignHCenter
                    text: "No notifications"; color: Theme.textTertiary
                    font.family: Theme.fontUi; font.pixelSize: root.theme.fs(14)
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
