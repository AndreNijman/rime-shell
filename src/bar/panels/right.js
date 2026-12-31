// Panels that open from the bar's right side. One line each; panels/README.md
// says what the fields are.
var PANELS = {
    quick: { kind: "right", file: "QuickPanel.qml", button: "barQuick", title: "Quick settings" },
    // One file, one instance: the tabs stay where they are.
    wifi:      { kind: "right", file: "NetworkPanel.qml", button: "barNetwork",   title: "Wi-Fi" },
    bluetooth: { kind: "right", file: "NetworkPanel.qml", button: "barBluetooth", title: "Bluetooth" },
    vpn:       { kind: "right", file: "NetworkPanel.qml", button: "barVpn",       title: "VPN" },
    hotspot:   { kind: "right", file: "NetworkPanel.qml", button: "barHotspot",   title: "Hotspot" },
    sound:     { kind: "right", file: "SoundPanel.qml",   button: "barSound",     title: "Sound" },
    battery:   { kind: "right", file: "BatteryPanel.qml", button: "barBattery",   title: "Battery" },
    notifications: { kind: "right", file: "NotificationsPanel.qml", button: "barBell", title: "Notifications" }
};
