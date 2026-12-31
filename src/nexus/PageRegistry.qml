pragma Singleton
import QtQuick
import "../"
import "../services/config_tab"
import "../services/config_tab/pages"

// ─────────────────────────────────────────────────────────────────────────────
// PageRegistry — the single definition of the shell's settings pages.
//
// Settings are presented in one place: Nexus, through SettingsHost (UI/UX
// Phase 19). There used to be two — the dashboard's Config tab as well — and
// before this registry the dashboard tab hardcoded its own tab list AND its own
// five Loaders, so adding a page meant editing two lists. A page is declared
// once — id, title, icon, and the Component that renders it — and the host and
// the suites (settings-staged, nav-geometry) all read it from here.
//
// `group` is the navigation's section (UI/UX Phase 19b): the pages are listed
// in group order, and NavPane draws a section label above the first page of
// each group. Seventeen pages in one flat column read as a pile; five groups — what
// it looks like, how you drive it, who may reach what, the devices paired to it,
// and the machine itself — read as a map.
//
// `needsScreen` marks pages that consume refcounted telemetry services and must
// therefore be told whether they are genuinely on screen (see ServiceRef). Data
// & Storage and Misc do; getting it wrong on a new page means a poller that
// never stops, so it is declared rather than inferred.
//
// `shellOnly` marks pages that configure Rime Shell or Hyprland themselves (the
// bar, the layout, monitors through Hyprland, keybinds, the compositor). They
// are listed in the Shell's Nexus and left out of Rime Settings, the standalone
// app (settings.qml) that GNOME, KDE Plasma and COSMIC users open: there is no
// Shell and no Hyprland to configure there (rime-os docs/nixos/desktops.md §5).
// settings.qml sets `appMode`, and `pages` is then the list without them; every
// reader (SettingsHost, NavPane, IpcManager, search) reads `pages`, so a
// Shell-only page cannot be reached in the app by any path.
// ─────────────────────────────────────────────────────────────────────────────

QtObject {
    id: root

    // True in Rime Settings (settings.qml), false in the Shell.
    property bool appMode: false

    // `appOnly` is the other direction: About, which the Shell keeps inside
    // Misc (with the compositor and Shell rows), is a page of its own in the app.
    // In the Shell only the new look lists About; the classic one has it in Misc.
    readonly property var hostPages: root.allPages.filter(p => !root.appMode || !p.shellOnly)

    // `agentsOnly` pages are listed only while agent features are on, and the
    // group they share with Privacy is named for what is in it. SettingsHost
    // builds from `hostPages`, which does not change with the switch: a new
    // model would rebuild every page, the one holding the switch included.
    readonly property var pages: SettingsLook.on ? root._newPages : root._classicPages
    readonly property var _classicPages: root._classicPagesFrom(root.hostPages
            .filter(p => !p.newOnly && (root.appMode || !p.appOnly)))

    // The new look's list (SettingsLook): the same pages in its own order and
    // words. `art` is the line icon (LookIcon); `nav` is the sidebar's word
    // where the page's own title is longer.
    readonly property var _newList: [
        { id: "appearance",     group: "Look and feel", title: "Appearance", art: "palette", subtitle: "Top bar, wallpaper, colours, lock screen and shape" },
        { id: "layout",         group: "Look and feel", title: "Layout and behaviour", art: "layout", subtitle: "Size, clock, motion, spacing and notifications" },
        { id: "display",        group: "Look and feel", title: "Displays", art: "screen", subtitle: "Arrangement, resolution, scale, brightness and colour" },
        { id: "sound",          group: "Look and feel", title: "Sound", art: "vol", subtitle: "Output, microphone and the volume of each app" },
        { id: "input",          group: "Input", title: "Mouse, touchpad and keyboard", nav: "Mouse and keyboard", art: "mouse", subtitle: "Pointer, gestures, scrolling, key repeat and layout" },
        { id: "keybinds",       group: "Input", title: "Shortcuts", art: "keyb", subtitle: "Click a shortcut, then press the new keys" },
        { id: "privacy",        group: "Privacy", title: "Permissions", art: "eye", subtitle: "What each app can use, and what makes sure of it" },
        { id: "firewall",       group: "Privacy", title: "Firewall", art: "wall", subtitle: "What other devices on the network can reach here" },
        { id: "agents",         group: "Privacy", title: "Agents", art: "chat", subtitle: "The sandbox new agent sessions start in" },
        { id: "remote-devices", group: "Devices", title: "Paired devices", art: "phone", subtitle: "Phones and computers that can reach this one" },
        { id: "remote-pair",    group: "Devices", title: "Pair a device", art: "qr", subtitle: "Show a code and scan it with Rime Remote" },
        { id: "power",          group: "System", title: "Power", art: "batt", subtitle: "Power mode, charger and battery" },
        { id: "lid",            group: "System", title: "Closing the lid", art: "lid", subtitle: "What happens when you shut the laptop, and what happened last time" },
        { id: "data",           group: "System", title: "Storage and recording", art: "disk", subtitle: "Disks, memory, clipboard and screen recordings" },
        { id: "gaming",         group: "System", title: "Gaming", art: "game", subtitle: "Gaming Mode, controllers and speed while you play" },
        { id: "desktops",       group: "System", title: "Desktops", art: "desks", subtitle: "Other desktops beside Rime's own" },
        { id: "updates",        group: "System", title: "Updates", art: "up", subtitle: "Whether a newer Rime is out, and what the last update changed" },
        { id: "about",          group: "System", title: "About", art: "info", subtitle: "Rime, this computer and where the code lives" },
        { id: "recovery",       group: "Advanced", title: "Recovery", art: "life", subtitle: "Health, repairs, going back, and ways in when something breaks" },
        { id: "blueprint",      group: "Advanced", title: "Blueprint", art: "plan", subtitle: "How this computer should be set up, and what differs" },
        { id: "misc",           group: "Advanced", title: "Other settings", art: "tools", subtitle: "Terminal, session, app search and resets" }
    ]
    readonly property var _newPages: {
        const out = []
        for (const n of root._newList) {
            const p = root.hostPages.find(q => q.id === n.id)
            if (p && (!p.agentsOnly || SettingsService.agentsEnabled)) out.push(Object.assign({}, p, n))
        }
        return out
    }
    function _classicPagesFrom(list) { return SettingsService.agentsEnabled ? list
        : list.filter(p => !p.agentsOnly)
              .map(p => p.group === "Privacy & agents" ? Object.assign({}, p, { group: "Privacy" }) : p) }

    readonly property var allPages: [
        {
            "id": "appearance",
            "shellOnly": true,
            "group": "Look & feel",
            "title": "Appearance",
            "subtitle": "Palette, wallpaper, lock screen, shape",
            "icon": "󰏘",
            "needsScreen": false,
            "component": appearanceComp
        },
        {
            "id": "layout",
            "shellOnly": true,
            "group": "Look & feel",
            "title": "Layout & Behavior",
            "subtitle": "Scaling, bar, clock, notifications, motion, dimensions",
            "icon": "󰕰",
            "needsScreen": false,
            "component": layoutComp
        },
        {
            "id": "display",
            "shellOnly": true,
            "group": "Look & feel",
            "title": "Display",
            "subtitle": "Resolution, refresh, scale, rotation, arrangement",
            "icon": "󰍹",
            "needsScreen": false,
            "component": displayComp
        },
        {
            "id": "sound",
            "shellOnly": true,
            // The new look's: the classic one has its sound in the dashboard.
            "newOnly": true,
            "group": "Look & feel",
            "title": "Sound",
            "subtitle": "Output, microphone and the volume of each app",
            "icon": "󰕾",
            "needsScreen": true,
            "component": soundComp
        },
        {
            "id": "input",
            "shellOnly": true,
            "group": "Input",
            "title": "Input",
            "subtitle": "Touchpad, mouse, keyboard repeat",
            "icon": "󰟸",
            "needsScreen": false,
            "component": inputComp
        },
        {
            "id": "keybinds",
            "shellOnly": true,
            "group": "Input",
            "title": "Keybinds",
            "subtitle": "Shortcuts for every popup",
            "icon": "󰌌",
            "needsScreen": false,
            "component": keybindsComp
        },
        {
            "id": "privacy",
            "shellOnly": false,
            "group": "Privacy & agents",
            "title": "Privacy & Permissions",
            "subtitle": "Camera, microphone, capture, files, and who enforces each",
            "icon": "󰒃",
            // PermissionsService runs one `rime permissions list --json` per
            // sweep, and that command runs a `flatpak info` per installed
            // application. Getting this wrong means a burst of Flatpak
            // processes every 30 seconds until logout.
            "needsScreen": true,
            "component": privacyComp
        },
        {
            "id": "firewall",
            "shellOnly": false,
            "group": "Privacy & agents",
            "title": "Firewall",
            "subtitle": "What is reachable from the network, and what you opened",
            "icon": "󰕥",
            // FirewallService runs three reads on a slow sweep while this page
            // is looked at, and nothing at all when it is not.
            "needsScreen": true,
            "component": firewallComp
        },
        {
            "id": "agents",
            "shellOnly": false,
            "agentsOnly": true,
            "group": "Privacy & agents",
            "title": "Agents",
            "subtitle": "The sandbox new agent sessions start in",
            "icon": "󰚩",
            // AgentService forks `rime agent list` on a timer and is
            // refcounted on it. The page lists what is running so it can show
            // each session's own mode, so it holds a ref and has to be told
            // whether anyone is looking.
            "needsScreen": true,
            "component": agentsComp
        },
        {
            "id": "remote-pair",
            "shellOnly": false,
            "group": "Devices",
            "title": "Pair a device",
            "subtitle": "Show a code for Rime Remote on your phone to scan",
            "icon": "",
            // Stronger than elsewhere: `rime remote pair` MINTS a one-time
            // token, so this page must not be built for somebody who never
            // opened it.
            "needsScreen": true,
            "component": remotePairComp
        },
        {
            "id": "remote-devices",
            "shellOnly": false,
            "group": "Devices",
            "title": "Paired devices",
            "subtitle": "Every phone that can reach this machine, and how to revoke one",
            "icon": "",
            "needsScreen": true,
            "component": remoteDevicesComp
        },
        {
            "id": "data",
            "shellOnly": false,
            "group": "System",
            "title": "Data & Storage",
            "subtitle": "Disks, memory, clipboard, recording audio",
            "icon": "󰋊",
            "needsScreen": true,
            "component": dataComp
        },
        {
            "id": "lid",
            "shellOnly": false,
            "group": "System",
            "title": "Closing the Lid",
            "subtitle": "What a shut lid does while work is running, and what it cost last time",
            "icon": "󰶐",
            // LidService runs `rime lid status --json` and `rime lid report
            // --json` one after the other on a sweep timer while this page is
            // looked at, and nothing at all when it is not. Getting this wrong
            // means two `rime` processes every 15 seconds until logout.
            "needsScreen": true,
            "component": lidComp
        },
        {
            "id": "gaming",
            "shellOnly": false,
            "group": "System",
            "title": "Gaming",
            "subtitle": "Gaming Mode, what it needs, and the performance policy",
            "icon": "󰊴",
            // GamingService runs `rime gaming` and `rime mode status` when the
            // page is opened and when the user presses Refresh, and nothing on
            // a timer — `rime mode set --auto` is one-shot by design, so a
            // poller here would be the shell inventing a daemon the OS declined
            // to ship. Nothing to refcount, so nothing to tell about the screen.
            "needsScreen": false,
            "component": gamingComp
        },
        {
            "id": "power",
            "shellOnly": false,
            "group": "System",
            "title": "Power",
            "subtitle": "Power tier, switching with the charger, battery charge limit",
            "icon": "󰂄",
            // Reads rimed's AutoSwitch and battery thresholds when it arrives
            // on screen, and holds PowerProfileService (whose rimed fallback
            // polls) only while it is looked at.
            "needsScreen": true,
            "component": powerComp
        },
        {
            "id": "desktops",
            "shellOnly": false,
            "group": "System",
            "title": "Desktops",
            "subtitle": "GNOME, KDE Plasma and COSMIC beside Rime's own sessions",
            "icon": "󰍺",
            "needsScreen": false,
            "component": desktopsComp
        },
        {
            "id": "updates",
            "shellOnly": false,
            "group": "System",
            "title": "Updates",
            "subtitle": "Whether a newer Rime is out, and what the last update changed live",
            "icon": "󰚰",
            // Re-reads /run/rime-live/status.json and /run/rime-update/state on
            // a slow timer while the page is looked at, and nothing at all when
            // it is not.
            "needsScreen": true,
            "component": updatesComp
        },
        {
            "id": "recovery",
            "shellOnly": false,
            "group": "System",
            "title": "Recovery",
            "subtitle": "Health, rollback, repair, ways back in",
            "icon": "󰑙",
            // RecoveryService runs `rime recover status --json` and
            // `rime doctor --json` on a sweep timer while this page is looked
            // at, and nothing at all when it is not. Getting this wrong means
            // two `rime` processes every 20 seconds until logout.
            "needsScreen": true,
            "component": recoveryComp
        },
        {
            "id": "blueprint",
            "shellOnly": false,
            "group": "System",
            "title": "Blueprint",
            "subtitle": "What this machine should be, and what differs",
            "icon": "󰦑",
            "needsScreen": false,
            "component": blueprintComp
        },
        {
            "id": "misc",
            "shellOnly": true,
            "group": "System",
            "title": "Misc",
            "subtitle": "Compositor, release notes, about",
            "icon": "󰒓",
            // SystemStats lives in the About area and shells out to collect
            // distro/kernel/uptime/packages, so this page has to be told
            // whether anyone is looking.
            "needsScreen": true,
            "component": miscComp
        },
        {
            "id": "about",
            "shellOnly": false,
            "appOnly": true,
            "group": "System",
            "title": "About",
            "subtitle": "Rime OS, this machine, and where the code lives",
            "icon": "󰋽",
            // SystemStats again: one subprocess, only while looked at.
            "needsScreen": true,
            "component": aboutComp
        }
    ]

    function pageFor(id) {
        for (const p of root.pages)
            if (p.id === id)
                return p
        return null
    }

    function has(id) {
        return root.pageFor(id) !== null
    }

    readonly property string firstId: root.pages.length > 0 ? root.pages[0].id : ""

    // The components live here rather than inline in the list so the list stays
    // readable and each page is named once.
    readonly property Component appearanceComp: Component {
        AppearancePage {}
    }
    readonly property Component layoutComp: Component {
        LayoutPage {}
    }
    readonly property Component dataComp: Component {
        DataPage {}
    }
    readonly property Component inputComp: Component {
        InputPage {}
    }
    readonly property Component displayComp: Component {
        DisplayPage {}
    }
    readonly property Component blueprintComp: Component {
        BlueprintPage {}
    }
    readonly property Component gamingComp: Component {
        GamingPage {}
    }
    readonly property Component updatesComp: Component {
        UpdatesPage {}
    }
    readonly property Component recoveryComp: Component {
        RecoveryPage {}
    }
    readonly property Component privacyComp: Component {
        PrivacyPage {}
    }
    readonly property Component agentsComp: Component {
        AgentsPage {}
    }
    readonly property Component lidComp: Component {
        LidPage {}
    }
    readonly property Component firewallComp: Component {
        FirewallPage {}
    }
    readonly property Component remotePairComp: Component {
        RemotePairPage {}
    }
    readonly property Component remoteDevicesComp: Component {
        RemoteDevicesPage {}
    }
    readonly property Component keybindsComp: Component {
        KeybindsPage {}
    }
    readonly property Component powerComp: Component {
        PowerPage {}
    }
    readonly property Component desktopsComp: Component {
        DesktopsPage {}
    }
    readonly property Component miscComp: Component {
        MiscPage {}
    }
    readonly property Component soundComp: Component {
        SoundPage {}
    }
    readonly property Component aboutComp: Component {
        AboutPage {}
    }
}
