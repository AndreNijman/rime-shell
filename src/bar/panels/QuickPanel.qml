import QtQuick
import Quickshell.Services.Pipewire
import Quickshell.Services.UPower
import "../"
import "../state"
import "../../"
import "../../components"
import "../../nexus"
import "../../services"
import "../../services/home"
import "../icons.js" as Icons

// Quick settings: the switches, sound and brightness, and the way to the rest.
// What a switch does is services/home/QuickToggles.qml, as in the Dashboard.
BarPanel {
    id: root
    panelWidth: root.theme.px(388)
    onClosed: root.rest = false
    property bool rest: false            // the switches used less often, unfolded

    QuickToggles { id: quick; onScreen: root.shown }
    ServiceRef { service: PowerProfileService; active: root.shown }

    function network(page) { Popups.closeAll(); BarState.asked = root.screenName; Popups.networkPage = page; Popups.networkOpen = true }
    function panel(flag) { Popups.closeAll(); BarState.asked = root.screenName; Popups[flag] = true }
    function settings(page) { Popups.closeAll(); NexusState.openAt(page, root.screenName) }
    onOpened: BrightnessService.refresh()

    readonly property string tier: PowerProfileService.current
    function nextTier() {
        const all = PowerProfileService.hasPerformance ? ["power-saver", "balanced", "performance"] : ["power-saver", "balanced"]
        PowerProfileService.setProfile(all[(all.indexOf(root.tier) + 1) % all.length])
    }

    component Tile: BarTile { width: (root.contentWidth - tiles.spacing) / 2 }

    Grid {
        id: tiles
        columns: 2; spacing: root.theme.px(8)
        width: root.contentWidth

        Tile {
            readonly property bool up: quick.wifiOn && !quick.hotspotOn
            art: Icons.wifi(3, false); label: "Wi-Fi"; on: up; more: true
            sub: up ? (quick.wifiSSID !== "" ? quick.wifiSSID : "Not connected") : quick.hotspotOn ? "Used by the hotspot" : "Off"
            onToggled: quick._wifiToggle(); onOpened: root.network("wifi")
        }
        Tile {
            icon: "bluetooth"; label: "Bluetooth"; on: quick.btOn; more: true
            sub: quick.btOn ? (quick.btDevice !== "" ? quick.btDevice : "On") : "Off"
            onToggled: quick._btToggle(); onOpened: root.network("bluetooth")
        }
        Tile {
            icon: "moon"; label: "Do not disturb"; on: ShellState.dnd
            sub: on ? "On" : "Off"
            onToggled: quick._dndToggle()
        }
        Tile {
            icon: "cup"; label: "Keep awake"; on: quick.caffeineOn
            sub: on ? "On" : "Off"
            onToggled: quick._caffeineToggle()
        }
        Tile {
            icon: "leaf"; label: "Power"; on: root.tier !== "balanced"; more: ShellState.hasBattery
            sub: root.tier === "power-saver" ? "Power saver" : root.tier === "performance" ? "Performance" : "Balanced"
            onToggled: root.nextTier(); onOpened: root.panel("batteryOpen")
        }
        Tile {
            icon: "vpn"; label: "VPN"; on: ShellState.vpnActive; more: true
            sub: on ? "Connected" : "Off"
            onToggled: root.network("vpn"); onOpened: root.network("vpn")
        }
        Tile {
            icon: "night"; label: "Night light"; on: quick.nightLightOn
            sub: quick.nightLightSub !== "" ? quick.nightLightSub : "Off"
            onToggled: quick._nightLightToggle()
        }
        Tile {
            icon: "plane"; label: "Airplane mode"; on: quick.airplaneOn
            sub: on ? "On" : "Off"
            onToggled: quick._airplaneToggle()
        }
        Tile {
            icon: "focus"; label: "Focus"; on: ShellState.focusMode
            sub: on ? "On" : "Hides the bar"
            onToggled: FocusMode.toggle()
        }
        Tile {
            icon: "record"; label: "Record"; on: ShellState.screenRecord || ScreenRecService.recording
            more: BarState.panels.record !== undefined
            onOpened: { Popups.closeAll(); BarState.asked = root.screenName; if (ScreenRecService.recording) Popups.barPanel = "record"; else ShellState.screenRecord = true }
            sub: ScreenRecService.recording ? "Recording" : "Screen"
            onToggled: {
                if (ScreenRecService.recording) ScreenRecService.stopRecording()
                else if (ShellState.screenRecord) ScreenRecService.cancelSetup()
                else { Popups.closeAll(); ShellState.screenRecord = true }
            }
        }

        Tile {
            visible: root.rest
            icon: "hotspot"; label: "Hotspot"; on: quick.hotspotOn || quick.hotspotBusy; more: true
            sub: quick.hotspotLabel !== "" ? quick.hotspotLabel : on ? "On" : "Off"
            onToggled: quick._hotspotToggle(); onOpened: root.network("hotspot")
        }
        Tile {
            visible: root.rest
            icon: "lid"; label: quick.lidTile.label; on: quick.lidTile.on; more: true
            sub: quick.lidTile.sublabel
            onToggled: quick._lidToggle(); onOpened: root.settings("lid")
        }
        Tile {
            visible: root.rest
            icon: "note"; label: "Notepad"; on: NotepadState.open
            sub: on ? "Open" : ""
            onToggled: { const up = NotepadState.open; Popups.closeAll(); if (up) NotepadState.close(); else NotepadState.openAt(root.screenName) }
        }
        // Hyprland's screen shaders: a press goes to the next one, then off.
        Tile {
            visible: root.rest && CompositorService.can.screenShader
            icon: "filter"; label: "Filter"; on: quick.currentFilter !== ""
            sub: on ? quick.currentFilter : "Off"
            onToggled: quick.nextFilter()
        }
        Repeater {
            model: root.rest ? quick.pluginTiles.tiles : []
            delegate: Tile {
                required property var modelData
                icon: "plug"; label: modelData.label; on: modelData.on; sub: modelData.sublabel
                onToggled: quick.pluginTiles.toggle(modelData.pluginId)
            }
        }
    }

    BarCard {
        width: root.contentWidth
        gap: root.theme.px(6)
        BarSlider {
            id: volume
            readonly property var sink: Pipewire.defaultAudioSink
            readonly property bool there: sink !== null && sink.ready && sink.audio !== null
            PwObjectTracker { objects: volume.sink ? [volume.sink] : [] }
            width: parent.width
            label: "Volume"; active: there
            mutable: there
            muted: there && sink.audio.muted
            value: there ? sink.audio.volume : 0
            art: Icons.volume(value > 0.5 ? 2 : value > 0 ? 1 : 0, muted)
            onMoved: v => { if (there) { sink.audio.volume = v; if (sink.audio.muted && v > 0) sink.audio.muted = false } }
            onMuteToggled: if (there) sink.audio.muted = !sink.audio.muted
        }
        BarSlider {
            visible: BrightnessService.max > 0
            width: parent.width
            label: "Brightness"; icon: "sun"
            value: BrightnessService.value
            onMoved: v => BrightnessService.set(v)
        }
        // External displays that can be dimmed (DDC/CI).
        Repeater {
            model: BrightnessService.ddcMonitors
            BarSlider {
                required property var modelData
                width: parent.width
                label: "External display brightness"; icon: "screen"
                active: modelData.value >= 0
                value: Math.max(0, modelData.value)
                onMoved: v => BrightnessService.setDdc(modelData.bus, v)
            }
        }
    }

    BarPart {
        width: root.contentWidth
        height: root.theme.px(32)
        BarGlyphButton { icon: "sliders"; label: "Settings"; onActivated: root.settings("") }
        BarButton {
            id: more
            objectName: "quickMore"
            anchors.centerIn: parent
            height: root.theme.px(32)
            ink: Theme.textSecondary
            readonly property var cell: UPower.displayDevice
            function span(s) { const m = Math.round(s / 60), h = Math.floor(m / 60); return h > 0 ? h + " h " + m % 60 + " min" : m + " min" }
            readonly property string charge: !ShellState.hasBattery || !cell || !cell.ready ? ""
                : Math.round(cell.percentage * 100) + "%" + (cell.timeToEmpty > 0 ? ", " + span(cell.timeToEmpty) + " left" : cell.timeToFull > 0 ? ", full in " + span(cell.timeToFull) : "")
            label: (root.rest ? "Fewer" : "More") + " quick settings"
            tip: ""
            onActivated: root.rest = !root.rest
            BarText { k: root.k; text: more.charge; visible: text !== ""; color: Theme.textSecondary; font.weight: Font.Normal }
            BarIcon {
                name: "chevron"; color: Theme.textSecondary; size: root.theme.px(16)
                rotation: root.rest ? 180 : 0
                Behavior on rotation { enabled: !Motion.reduced; MotionFade { role: "state" } }
            }
        }
        BarGlyphButton {
            anchors.right: parent.right
            icon: "power"; label: "Power menu"
            onActivated: root.panel("archMenuOpen")
        }
    }
}
