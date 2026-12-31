pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import "../"

// What the desktop's right-click menu offers and does, for the classic menu
// (popups/ContextMenu.qml) and the new bar's (bar/panels/DesktopPanel.qml).
//
// Deliberately short, and deliberately the same set the labwc root menu
// offered: this replaces that menu, it does not become a second launcher.
// Rime Shell already owns app launching, settings and power.
Singleton {
    id: root

    readonly property var entries: [
        { label: "Terminal",             action: "terminal",   icon: "terminal", separator: false },
        { label: "Apps",                 action: "launcher",   icon: "grid",     separator: false },
        { label: "Wallpaper…",           action: "wallpaper",  icon: "image",    separator: false },
        { label: "Settings",             action: "settings",   icon: "sliders",  separator: false },
        { separator: true },
        { label: "Restart Rime Shell",   action: "restart",    icon: "update",   separator: false },
        { label: "Reload compositor",    action: "reload",     icon: "reboot",   separator: false },
        { separator: true },
        { label: "Lock",                 action: "lock",       icon: "lock",     separator: false },
        { label: "Log out",              action: "logout",     icon: "logout",   separator: false }
    ]

    function run(action) {
        switch (action) {
        // The user's default terminal (xdg-terminal-exec first), the same
        // launcher the search verbs and the Wi-Fi editor use.
        case "terminal":  proc.exec(["sh", Quickshell.shellDir + "/src/scripts/rime-terminal.sh"]); break
        case "launcher":  proc.exec(["rime", "shell", "launcher"]); break
        case "wallpaper": proc.exec(["rime", "shell", "wallpaper"]); break
        case "settings":  proc.exec(["rime", "shell", "settings"]); break
        case "restart":   proc.exec(["/usr/libexec/rime-shell-autostart"]); break
        // Compositor-neutral: each session's reload verb differs, so ask the
        // helper rather than teaching this menu about three compositors.
        case "reload":    proc.exec(["/usr/libexec/rime-compositor-reload"]); break
        case "lock":      proc.exec(["rime", "shell", "lock"]); break
        case "logout":    proc.exec(["/usr/libexec/rime-session-logout"]); break
        }
    }
    Process { id: proc }
}
