import QtQuick
import Quickshell
import Quickshell.Services.UPower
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
    onVisibleChanged: if (visible) Radios.readData()

    readonly property var battery: UPower.displayDevice
    readonly property string batteryLine: {
        const b = root.battery
        if (!b || !b.ready || !b.isLaptopBattery) return ""
        if (PhoneBattery.plugged && !PhoneBattery.charging) return PhoneBattery.percent + "%, plugged in but running down"
        const s = PhoneBattery.plugged ? b.timeToFull : b.timeToEmpty, m = Math.round(s / 60)
        // Hardly drawing anything, it promises days: that is not a forecast.
        const span = m <= 0 || m > 48 * 60 ? "" : ", about " + (m < 60 ? m + " min" : Math.round(m / 60) + " h") + (PhoneBattery.plugged ? " to full" : " left")
        return PhoneBattery.percent + "%" + (span === "" && PhoneBattery.plugged && !PhoneBattery.full ? ", plugged in" : span)
    }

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
            x: Phone.edge; y: Phone.statusHeight; width: parent.width - 2 * Phone.edge; height: root.theme.px(56)
            Column {
                anchors { left: parent.left; right: clear.left; verticalCenter: parent.verticalCenter }
                Text {
                    text: Time.format("ddd, d MMMM"); color: Theme.textPrimary
                    font.family: PhoneLook.font; font.pixelSize: root.theme.fs(18); font.weight: Font.DemiBold
                }
                Text {
                    visible: text !== ""
                    text: root.batteryLine; color: Theme.textSecondary
                    font.family: PhoneLook.font; font.pixelSize: root.theme.fs(13)
                }
            }
            TouchButton {
                id: clear
                anchors { right: power.left; rightMargin: root.theme.px(8); verticalCenter: parent.verticalCenter }
                visible: NotificationService.count > 0
                label: "Clear"; fill: Theme.surfaceHigh
                onTapped: NotificationService.dismissAll()
            }
            TouchButton {
                id: power
                anchors { right: parent.right; verticalCenter: parent.verticalCenter }
                glyph: "󰐥"; name: "Power"; fill: Theme.surfaceHigh
                onTapped: MobileState.openSheet("power")
            }
        }

        // The newest at the bottom, nearest the thumb.
        ListView {
            id: stack
            anchors { top: head.bottom; bottom: controls.top; bottomMargin: root.theme.px(8); left: parent.left; right: parent.right
                      leftMargin: Phone.edge; rightMargin: Phone.edge }
            clip: true
            verticalLayoutDirection: ListView.BottomToTop
            spacing: root.theme.px(8)
            model: ScriptModel { values: MobileNotes.keys }
            delegate: NotificationCard {
                required property string modelData
                readonly property var group: MobileNotes.group(modelData)
                width: stack.width
                notes: group ? group.notes : []; name: group ? group.name : ""
                foldable: true; open: MobileNotes.isOpen(modelData)
                onFolded: MobileNotes.toggle(modelData)
            }
            // Above them all, what can wait.
            footer: Column {
                width: stack.width
                visible: MobileNotes.quiet.length > 0
                height: visible ? implicitHeight : 0
                TouchButton {
                    id: calm
                    label: MobileNotes.quiet.length + " quiet"; glyph: MobileNotes.quietOpen ? "󰅀" : "󰅃"; glyphSize: root.theme.fs(18)
                    ink: Theme.textSecondary
                    onTapped: MobileNotes.quietOpen = !MobileNotes.quietOpen
                }
                Repeater {
                    model: MobileNotes.quietOpen ? MobileNotes.quiet : []
                    Item {
                        id: line
                        required property var modelData
                        width: stack.width; height: Phone.touch
                        Text {
                            anchors { left: parent.left; right: parent.right; margins: root.theme.px(18); verticalCenter: parent.verticalCenter }
                            elide: Text.ElideRight; textFormat: Text.PlainText
                            text: MobileNotes.nameFor(line.modelData) + ": " + line.modelData.summary; color: Theme.textSecondary
                            font.family: PhoneLook.font; font.pixelSize: root.theme.fs(14)
                        }
                        MouseArea { anchors.fill: parent; onClicked: MobileNotes.open(line.modelData) }
                    }
                }
            }
            boundsBehavior: Flickable.DragOverBounds
            // Pushed on past its newest, the whole shade goes up.
            onDragEnded: if (contentY - (originY + contentHeight - height) > root.theme.px(56)) MobileState.setShade(false)
        }
        // What is scrolled under the header goes out softly.
        Rectangle {
            anchors { top: stack.top; left: stack.left; right: stack.right }
            height: root.theme.px(20); visible: stack.contentHeight > stack.height
            gradient: Gradient {
                GradientStop { position: 0; color: Theme.surfaceBase }
                GradientStop { position: 1; color: Qt.alpha(Theme.surfaceBase, 0) }
            }
        }
        Text {
            visible: NotificationService.count === 0
            anchors { horizontalCenter: stack.horizontalCenter; bottom: stack.bottom; bottomMargin: root.theme.px(16) }
            text: "No notifications"; color: Theme.textTertiary
            font.family: PhoneLook.font; font.pixelSize: root.theme.fs(14)
        }

        Column {
            id: controls
            anchors { bottom: grip.top; left: parent.left; right: parent.right; leftMargin: Phone.edge; rightMargin: Phone.edge }
            spacing: root.theme.px(8)

            PlayerBar { width: parent.width }
            Grid {
                id: tiles
                width: parent.width
                columns: 2
                spacing: root.theme.px(8)
                readonly property real w: (width - spacing) / 2

                QuickTile {
                    width: tiles.w; more: "wifi"; enabled: Radios.wifi !== null
                    glyph: on ? "󰤨" : "󰤭"; label: "Wi-Fi"; on: Radios.wifiOn
                    detail: Radios.wifi === null ? "No Wi-Fi" : !on ? "Off" : Radios.network ? Radios.network.name : "Not connected"
                    onToggled: Radios.toggleWifi()
                }
                QuickTile {
                    width: tiles.w; enabled: Radios.modem
                    glyph: "󰒢"; label: "Mobile data"; on: Radios.modem && Radios.dataOn
                    detail: !Radios.modem ? "No modem" : on ? "On" : "Off"
                    onToggled: Radios.toggleData()
                }
                QuickTile {
                    width: tiles.w; glyph: on ? "󰂛" : "󰂚"; label: "Do not disturb"; on: ShellState.dnd
                    detail: on ? "On" : "Off"
                    onToggled: ShellState.dnd = !ShellState.dnd
                }
                // A list more than a switch: the tap is the list.
                QuickTile {
                    width: tiles.w; enabled: Radios.bluetooth !== null
                    glyph: Radios.bluetoothOn ? "󰂯" : "󰂲"; label: "Devices"; on: Radios.headset !== null
                    detail: Radios.bluetooth === null ? "No Bluetooth" : !Radios.bluetoothOn ? "Off" : Radios.connected || "None connected"
                    onToggled: MobileState.openSheet("bluetooth")
                }
            }
            Row {
                id: minis
                width: parent.width
                spacing: root.theme.px(8)
                readonly property int many: Torch.available ? 6 : 5
                readonly property real w: (width - (many - 1) * spacing) / many
                MiniTile { visible: Torch.available; width: minis.w; glyph: "󰉄"; name: "Torch"; on: Torch.on; onTapped: Torch.toggle() }
                MiniTile { width: minis.w; glyph: "󰀝"; name: "Flight mode"; on: ShellState.airplane; onTapped: Radios.toggleAirplane() }
                MiniTile { width: minis.w; glyph: "󰌪"; name: "Battery saver"; on: PowerProfileService.current === "power-saver"
                           onTapped: PowerProfileService.setProfile(on ? "balanced" : "power-saver") }
                MiniTile { width: minis.w; glyph: "󰖔"; name: "Night light"; on: CompositorService.nightLightActive
                           enabled: CompositorService.nightLightSupported && CompositorService.nightLightError === ""
                           onTapped: CompositorService.setNightLight(!on) }
                MiniTile { width: minis.w; glyph: "󰔎"; name: "Dark theme"; on: WallpaperService.mode === "dark"
                           onTapped: WallpaperService.setMode(on ? "light" : "dark") }
                MiniTile { width: minis.w; glyph: "󰅶"; name: "Keep awake"; on: ShellState.caffeine; onTapped: ShellState.caffeine = !ShellState.caffeine }
            }
            Row {
                id: bars
                width: parent.width
                spacing: root.theme.px(8)
                readonly property real w: BrightnessService.available && MobileVolume.ready ? (width - spacing) / 2 : width
                TouchSlider {
                    width: bars.w
                    visible: BrightnessService.available
                    glyph: "󰃠"; name: "Brightness"
                    value: Math.sqrt(BrightnessService.value)      // the panel is linear, the eye is not
                    floor: 0.05             // a black screen cannot be turned back up
                    onMoved: v => BrightnessService.set(v * v)
                }
                TouchSlider {
                    width: bars.w
                    visible: MobileVolume.ready
                    glyph: MobileVolume.glyph; name: "Volume"
                    value: MobileVolume.value
                    onMoved: v => MobileVolume.set(v)
                    onGlyphTapped: MobileVolume.toggleMute()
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
