import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Services.UPower
import "../src"
import "../src/services"
import "../src/nexus"
import "../src/modules/Right"
import "../src/popups"

// ─────────────────────────────────────────────────────────────────────────────
// rough-edges-test.qml — bar controls that did nothing, or the wrong thing,
// in real windows on a headless compositor. Driven by
// tests/run-rough-edges-test.sh, which provides a private session bus (the
// shell's notification server registers there) and a fake UPower on a private
// system bus (a laptop battery at 80 %, on battery, 8 h to empty).
//
// The modules are the shipped files; the test window stands in for the bar.
//
//   bell     no dot with nothing unread; a notification sent over D-Bus puts
//            the dot up and its count in the accessible name; opening the
//            notification centre clears it, and it stays clear after the
//            centre closes; the next notification puts it back.
//   battery  a click on the icon opens the battery pane (Popups.batteryOpen),
//            a second closes it; the pane shows 80 % and "On battery, 8 h
//            left"; its link opens Settings at the Power page.
//   clock    a click opens the Dashboard on Home on the bar's screen, a second
//            closes it, and nothing a click does changes what the clock
//            shows; seconds and the date come from the two settings.
//   tooltips each of the three says its name and, where it has one, its
//            shortcut, read from KeybindService (the bell's SUPER + N, the
//            clock's SUPER + D; the battery has no default binding).
//   osd      the level capsule shown while the Dashboard has the notch sits
//            below the Dashboard on that screen, not on its clock (at the
//            bottom edge when the Dashboard leaves no room below it), at
//            the bottom edge under Settings, and in the notch's band
//            everywhere else.
// ─────────────────────────────────────────────────────────────────────────────

ShellRoot {
    id: root

    property int passed: 0
    property int failed: 0

    function check(name, cond, detail) {
        if (cond) { root.passed++; console.log("  PASS  " + name) }
        else      { root.failed++; console.log("  FAIL  " + name + (detail !== undefined ? " (" + detail + ")" : "")) }
    }

    function find(it, name) {
        if (!it) return null
        if (it.objectName === name) return it
        const kids = it.children || []
        for (let i = 0; i < kids.length; i++) {
            const r = root.find(kids[i], name)
            if (r) return r
        }
        return null
    }
    function findType(it, pred) {
        if (!it) return null
        if (pred(it)) return it
        const kids = it.children || []
        for (let i = 0; i < kids.length; i++) {
            const r = root.findType(kids[i], pred)
            if (r) return r
        }
        return null
    }
    // The BarTooltip a module owns: a window, so it sits in `data`, not in
    // `children`.
    function tipOf(it) {
        const d = it.data || []
        for (let i = 0; i < d.length; i++)
            if (d[i] && d[i].target !== undefined && d[i].delay !== undefined && d[i].text !== undefined)
                return d[i]
        return null
    }
    // The MouseArea a click lands on.
    function clickTarget(it) {
        return root.findType(it, x => x.pressAndHoldInterval !== undefined && x.acceptedButtons !== undefined)
    }

    FloatingWindow {
        id: bar
        implicitWidth: 360
        implicitHeight: 40
        visible: true
        color: "#101010"
        Row {
            anchors.centerIn: parent
            spacing: 8
            Battery       { id: battery }
            Clock         { id: clock; screenName: "TEST-1" }
            Notifications { id: bell }
        }
    }

    FloatingWindow {
        id: paneWin
        implicitWidth: 360
        implicitHeight: 260
        visible: true
        color: "#101010"
        BatteryPane {
            id: pane
            theme: ThemeSet { scale: 1 }
            width: 320
            onScreen: true
        }
    }

    Osd { id: osd; screen: Quickshell.screens[0] }

    Process {
        id: notify
        property string summary: ""
        command: ["gdbus", "call", "--session", "--dest", "org.freedesktop.Notifications",
                  "--object-path", "/org/freedesktop/Notifications",
                  "--method", "org.freedesktop.Notifications.Notify",
                  "rough-edges", "0", "", notify.summary, "body", "[]", "{}", "5000"]
    }
    function send(summary) { notify.summary = summary; notify.running = true }

    property int step: 0
    property var steps: [
        // ── bell ─────────────────────────────────────────────────────────────
        function () {
            const dot = root.find(bell, "unreadDot")
            root.check("the bell has an unread dot item", dot !== null)
            root.check("no dot while nothing is unread", dot && !dot.visible)
            root.send("first")
        },
        function () {
            const dot = root.find(bell, "unreadDot")
            root.check("a notification arrived", NotificationService.count === 1, "count " + NotificationService.count)
            root.check("a new notification puts the dot up", dot && dot.visible)
            root.check("the bell names the unread count", bell.label.indexOf("1 unread") >= 0, bell.label)
            Popups.notificationsOpen = true
        },
        function () {
            const dot = root.find(bell, "unreadDot")
            root.check("opening the centre reads them", NotificationService.unread === 0, "unread " + NotificationService.unread)
            Popups.notificationsOpen = false
        },
        function () {
            const dot = root.find(bell, "unreadDot")
            root.check("the dot stays down after the centre closes", dot && !dot.visible)
            root.check("the bell no longer says unread", bell.label.indexOf("unread") < 0, bell.label)
            root.send("second")
        },
        function () {
            const dot = root.find(bell, "unreadDot")
            root.check("the next notification puts the dot back", dot && dot.visible && NotificationService.unread === 1,
                       "unread " + NotificationService.unread)
        },
        // ── battery ──────────────────────────────────────────────────────────
        function () {
            root.check("the battery module is shown (fake UPower laptop battery)", battery.visible)
            const ma = root.clickTarget(battery)
            root.check("the battery icon has a click target", ma !== null)
            if (ma) ma.clicked(null)
            root.check("a click on the battery opens its pane", Popups.batteryOpen)
            if (ma) ma.clicked(null)
            root.check("a second click closes it", !Popups.batteryOpen)
            const pct = root.find(pane, "batteryPercent")
            const st = root.find(pane, "batteryStatus")
            root.check("the pane shows the level", pct && pct.text === "80%", pct ? pct.text : "none")
            root.check("the pane shows the time left", st && st.text === "On battery, 8 h left", st ? st.text : "none")
            root.check("the pane's battery state is not Item.state",
                       pane.batState === UPowerDeviceState.Discharging && typeof pane.state === "string",
                       pane.batState + " / " + typeof pane.state)
            // Two monitors: the Dashboard last opened on one, the battery
            // clicked on the other. Settings follows the click.
            pane.screenName = "TEST-B"
            Popups.dashboardScreen = "TEST-A"
            NexusState.screenName = "TEST-A"
            const link = root.find(pane, "batteryChargeLimitLink")
            root.check("the pane links to the charge limit", link !== null)
            if (link) link.activated()
            root.check("the link opens Settings at Power", NexusState.open && NexusState.page === "power",
                       NexusState.open + " " + NexusState.page)
            root.check("…on the screen of the bar the pane opened from, not the Dashboard's",
                       NexusState.screenName === "TEST-B", NexusState.screenName)
            NexusState.close()
            Popups.dashboardScreen = ""
            // What the pane says for the states it has no time estimate for.
            root.check("Unknown does not claim to be on battery",
                       pane.statusFor(UPowerDeviceState.Unknown) === "Charging state unknown",
                       pane.statusFor(UPowerDeviceState.Unknown))
            root.check("Empty and PendingDischarge say what they are",
                       pane.statusFor(UPowerDeviceState.Empty) === "Battery empty"
                       && pane.statusFor(UPowerDeviceState.PendingDischarge) === "Not charging",
                       pane.statusFor(UPowerDeviceState.Empty) + " / " + pane.statusFor(UPowerDeviceState.PendingDischarge))
            // No battery: the keybind's target opens nothing (the bar hides
            // the icon on such a machine).
            const had = ShellState.hasBattery
            ShellState.hasBattery = false
            IpcManager.battery.toggle()
            root.check("battery-toggle opens nothing on a machine with no battery", !Popups.batteryOpen)
            ShellState.hasBattery = had
            IpcManager.battery.toggle()
            root.check("…and opens the pane when there is one", Popups.batteryOpen === had)
            Popups.closeAll()
        },
        // ── clock ────────────────────────────────────────────────────────────
        function () {
            const before = clock.text
            const ma = root.clickTarget(clock)
            root.check("the clock has a click target", ma !== null)
            if (ma) ma.clicked({ button: Qt.LeftButton })
            root.check("a click on the clock opens the Dashboard on Home",
                       Popups.dashboardOpen && Popups.dashboardPage === "home", Popups.dashboardOpen + " " + Popups.dashboardPage)
            root.check("on the clock's own screen", Popups.dashboardScreen === "TEST-1", Popups.dashboardScreen)
            root.check("a click does not change what the clock shows", clock.text === before, before + " -> " + clock.text)
            if (ma) ma.clicked({ button: Qt.LeftButton })
            root.check("a second click closes it", !Popups.dashboardOpen)
            if (ma) ma.clicked({ button: Qt.RightButton })
            root.check("a right click is not a hidden date toggle", clock.text === before, before + " -> " + clock.text)
            SettingsService.set("clockSeconds", true)
            SettingsService.set("clockShowDate", true)
        },
        function () {
            const t = clock.text
            root.check("the seconds setting shows seconds", /\d:\d\d:\d\d/.test(t), t)
            root.check("the date setting shows the date first", t.indexOf(Time.format("ddd d MMM")) === 0, t)
            const name = String(clock.Accessible.name)
            root.check("the clock's accessible name leaves the seconds out (no announcement every second)",
                       !/\d:\d\d:\d\d/.test(name) && name.indexOf(Time.clock(false)) >= 0, name)
            SettingsService.set("clockSeconds", false)
            SettingsService.set("clockShowDate", false)
        },
        // ── tooltips ─────────────────────────────────────────────────────────
        function () {
            const b = root.tipOf(bell), c = root.tipOf(clock), t = root.tipOf(battery)
            root.check("the bell has a tooltip with its name and shortcut",
                       b && b.text === "Notifications  ·  " + KeybindService.shortcutText("notification-toggle")
                         && KeybindService.shortcutText("notification-toggle") !== "", b ? b.text : "none")
            root.check("the clock's tooltip names the calendar and its shortcut",
                       c && c.text.indexOf("Calendar") === 0 && c.text.indexOf("SUPER + D") > 0, c ? c.text : "none")
            root.check("the battery's tooltip names it", t && t.text === "Battery", t ? t.text : "none")
        },
        // ── osd ──────────────────────────────────────────────────────────────
        function () {
            const t = osd.theme
            root.check("with nothing open the capsule sits in the notch's band",
                       osd.margins.top === t.notchHeight + 14, osd.margins.top)
            Popups.dashboardScreen = Quickshell.screens[0].name
            Popups.dashboardOpen = true
            root.check("with the Dashboard open on its screen it sits below the Dashboard",
                       osd.margins.top >= t.notchHeight + t.dashboardHeight,
                       osd.margins.top + " < " + (t.notchHeight + t.dashboardHeight))
            root.check("…anchored to the top", osd.anchors.top && !osd.anchors.bottom)
            SettingsService.dashboardHeight = 2000   // past any screen here; 900 is past a 768-line one
            root.check("a Dashboard too tall for the capsule below it sends it to the bottom edge",
                       osd.anchors.bottom && !osd.anchors.top,
                       "height " + t.dashboardHeight + " on " + Quickshell.screens[0].height)
            SettingsService.dashboardHeight = 520
            Popups.dashboardScreen = "ELSEWHERE"
            root.check("the Dashboard on another screen leaves it where it was",
                       osd.margins.top === t.notchHeight + 14 && osd.anchors.top, osd.margins.top)
            Popups.dashboardOpen = false
            NexusState.openAt("power", Quickshell.screens[0].name)
        },
        function () {
            root.check("with Settings open on its screen it sits at the bottom edge",
                       osd.anchors.bottom && !osd.anchors.top,
                       "nexus " + NexusState.open + " on " + NexusState.effectiveScreen)
            NexusState.close()
            root.check("Settings closed puts it back in the notch's band",
                       osd.anchors.top && !osd.anchors.bottom && osd.margins.top === osd.theme.notchHeight + 14)
        }
    ]
    Timer {
        id: driver
        interval: 1200
        repeat: true
        running: true
        onTriggered: {
            if (root.step < root.steps.length) {
                root.steps[root.step]()
                root.step++
                return
            }
            driver.stop()
            console.log("passed=" + root.passed + " failed=" + root.failed)
            Qt.quit()
        }
    }
}
