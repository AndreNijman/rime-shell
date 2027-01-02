import QtQuick
import Quickshell.Services.Pipewire
import Quickshell.Services.UPower
import "../"
import "../components"
import "../modules/Right"
import "../nexus"
import "../services"
import "state"
import "icons.js" as Icons

// The right side: background apps, plugins, an update that asks for you, the
// keyboard layout, the connections, sound, battery, notifications and the
// quick controls. Each opens its panel; what is off stands back.
Row {
    id: root
    readonly property ThemeSet theme: ThemeSet { scale: Theme.factorForSize(Screen.width, Screen.height) }
    required property string screenName
    required property color  ink
    required property bool   onLight
    spacing: root.theme.px(2)

    function _toggle(flag) { const next = !Popups[flag]; Popups.closeAll(); BarState.asked = root.screenName; Popups[flag] = next }
    function _network(page) {
        const up = Popups.networkOpen && Popups.networkPage === page
        Popups.closeAll()
        if (up) return
        BarState.asked = root.screenName
        Popups.networkPage = page
        Popups.networkOpen = true
    }
    // A panel without an open flag of its own (panels/README.md). False while
    // there is no such panel: the icon then does what it did before.
    function _panel(key) {
        if (!BarState.panels[key]) return false
        const up = Popups.barPanel === key
        Popups.closeAll()
        if (!up) { BarState.asked = root.screenName; Popups.barPanel = key }
        return true
    }
    function _on(page) { return Popups.networkOpen && (Popups.networkPage || "wifi") === page }

    component Glyph: BarIcon { color: root.ink; size: root.theme.px(18) }

    BarTray { ink: root.ink }

    // Plugins paint themselves in the palette's colours, so they stand on it.
    Rectangle {
        visible: PluginService.pluginsFor("bar-widget").length > 0
        anchors.verticalCenter: parent.verticalCenter
        width: plugins.width + root.theme.px(16); height: root.theme.px(28)
        radius: height / 2
        color: Theme.background
        PluginWidgets { id: plugins; anchors.centerIn: parent; height: root.theme.px(24) }
    }

    BarButton {
        id: update
        objectName: "barUpdate"
        readonly property var view: UpdateStateService.indicator
        readonly property var notes: UpdateStateService.whatsNew
        visible: update.view.kind !== ""
        onVisibleChanged: if (!visible) menu.active = false
        ink: root.ink
        label: update.view.tooltip
        open: Popups.barPanel === "update" || menu.item !== null && menu.item.visible
        function settings() { Popups.closeAll(); NexusState.openAt("updates", root.screenName) }
        onActivated: {
            if (root._panel("update")) return
            if (update.notes === null) { update.settings(); return }
            const up = menu.active
            Popups.closeAll()
            menu.active = !up
        }
        Glyph {
            name: update.view.tone === "bad" ? "alert" : update.view.kind === "available" ? "update" : "restart"
            color: update.view.tone === "bad" ? Theme.statusOn("danger", root.onLight)
                 : update.view.tone === "warn" ? Theme.statusOn("attention", root.onLight) : root.ink
        }
        Loader {
            id: menu
            active: false
            sourceComponent: UpdateMenu {
                target: update
                view: update.view
                whatsNew: update.notes
                onOpenNotes: if (update.notes) ReleaseNotesService.show(update.notes.url, root.screenName)
                onOpenSettings: update.settings()
                onDismissed: Qt.callLater(function () { menu.active = false })
            }
        }
    }

    BarButton {
        objectName: "barKeyboard"
        visible: KeyboardLayoutService.available
        ink: root.ink; open: Popups.barPanel === "keyboard"
        label: "Keyboard layout: " + KeyboardLayoutService.currentName + (BarState.panels.keyboard ? "" : ". Click to switch")
        tip: "Keyboard layout: " + KeyboardLayoutService.currentName
        onActivated: if (!root._panel("keyboard")) KeyboardLayoutService.next()
        BarText { k: root.theme.scale; text: KeyboardLayoutService.current; color: root.ink; font.pixelSize: root.theme.fs(12); font.weight: Font.DemiBold }
    }

    NetworkStatus { id: net }

    BarButton {
        objectName: "barVpn"
        ink: root.ink; open: root._on("vpn")
        label: ShellState.vpnActive ? "VPN connected" : "VPN, off"
        tip: KeybindService.hint(label, "vpn-toggle")
        onActivated: root._network("vpn")
        Glyph { name: "vpn"; opacity: ShellState.vpnActive ? 1 : 0.45 }
    }
    BarButton {
        objectName: "barBluetooth"
        visible: net.bluetoothPresent
        ink: root.ink; open: root._on("bluetooth")
        label: net.bluetoothConnected ? "Bluetooth connected" : "Bluetooth, nothing connected"
        tip: KeybindService.hint(label, "bluetooth-toggle")
        onActivated: root._network("bluetooth")
        Glyph { name: "bluetooth"; opacity: net.bluetoothConnected ? 1 : 0.45 }
    }
    BarButton {
        objectName: "barHotspot"
        visible: ShellState.hotspot
        ink: root.ink; open: root._on("hotspot")
        label: "Hotspot on"
        tip: KeybindService.hint(label, "hotspot-toggle")
        onActivated: root._network("hotspot")
        Glyph { name: "hotspot" }
    }
    BarButton {
        id: lan
        objectName: "barNetwork"
        readonly property bool none: !net.wired && net.strength <= 0
        ink: root.ink; open: root._on("wifi")
        label: none ? "Network, not connected" : net.offline ? "Network, no internet"
             : net.limited ? "Network, limited" : net.wired ? "Network, wired" : "Network, Wi-Fi"
        tip: KeybindService.hint("Network", "wifi-toggle")
        onActivated: root._network("wifi")
        Glyph {
            art: net.wired ? Icons.icon("wired")
               : Icons.wifi(net.strength > 66 ? 3 : net.strength > 33 ? 2 : 1, lan.none)
            opacity: !net.wired && net.strength <= 0 ? 0.45 : 1
            color: net.wired || net.strength > 0
                   ? (net.offline ? Theme.statusOn("danger", root.onLight)
                      : net.limited ? Theme.statusOn("warning", root.onLight) : root.ink)
                   : root.ink
        }
    }

    BarButton {
        id: sound
        objectName: "barSound"
        readonly property var sink: Pipewire.defaultAudioSink
        readonly property bool ready: sound.sink !== null && sound.sink.ready && sound.sink.audio !== null
        readonly property bool muted: sound.ready && sound.sink.audio.muted
        readonly property real level: sound.ready ? sound.sink.audio.volume : 1
        PwObjectTracker { objects: sound.sink ? [sound.sink] : [] }
        ink: root.ink; open: Popups.audioOpen
        label: "Volume" + (sound.muted ? ", muted" : sound.ready ? ", " + Math.round(sound.level * 100) + "%" : "")
        tip: KeybindService.hint(label, "audioOut-toggle")
        onActivated: root._toggle("audioOpen")
        Glyph { art: Icons.volume(sound.level > 0.5 ? 2 : sound.level > 0 ? 1 : 0, sound.muted) }
        BarText {
            k: root.theme.scale
            visible: (SettingsService.showVolumePercent || sound.hovered) && sound.ready
            text: Math.round(sound.level * 100); color: root.ink
        }
    }

    BarButton {
        id: power
        objectName: "barBattery"
        readonly property var  cell: UPower.displayDevice
        readonly property int  pct: cell && cell.ready ? Math.round(cell.percentage * 100) : 0
        readonly property bool charging: cell && cell.ready
            ? cell.state === UPowerDeviceState.Charging || cell.state === UPowerDeviceState.PendingCharge
              || cell.state === UPowerDeviceState.FullyCharged : false
        visible: ShellState.hasBattery
        ink: root.ink; open: Popups.batteryOpen
        label: "Battery, " + power.pct + "%" + (power.charging ? ", charging" : "")
        tip: KeybindService.hint(label, "battery-toggle")
        onActivated: root._toggle("batteryOpen")
        BarBattery {
            anchors.verticalCenter: parent.verticalCenter
            k: root.theme.scale
            ink: root.ink
            level: power.pct / 100
            charging: power.charging
            fill: power.charging ? Theme.statusOn("success", root.onLight)
                : power.pct <= 10 ? Theme.statusOn("danger", root.onLight)
                : power.pct <= 30 ? Theme.statusOn("warning", root.onLight) : root.ink
        }
        BarText {
            k: root.theme.scale
            anchors.verticalCenter: parent.verticalCenter
            visible: SettingsService.showBatteryPercent || power.hovered
            text: power.pct; color: root.ink
        }
    }

    BarButton {
        id: bell
        objectName: "barBell"
        ink: root.ink; open: Popups.notificationsOpen
        label: "Notifications" + (ShellState.dnd ? ", do not disturb" : "")
             + (NotificationService.unread > 0 ? ", " + NotificationService.unread + " unread" : "")
        tip: KeybindService.hint("Notifications", "notification-toggle")
        onActivated: root._toggle("notificationsOpen")
        Glyph {
            name: ShellState.dnd ? "bellOff" : "bell"
            Rectangle {
                visible: NotificationService.unread > 0 && !Popups.notificationsOpen
                anchors.right: parent.right; anchors.top: parent.top
                width: root.theme.px(6); height: width; radius: width / 2
                // Rime Blue has 1.9 : 1 on a white wall: there the dot is ink.
                color: root.onLight ? root.ink : (Theme.darkSurface ? Theme.active : root.ink)
            }
        }
    }

    BarButton {
        objectName: "barQuick"
        ink: root.ink; open: Popups.quickOpen
        label: "Quick settings"
        tip: KeybindService.hint("Quick settings", "quick-toggle")
        onActivated: root._toggle("quickOpen")
        Glyph { name: "sliders" }
    }
}
