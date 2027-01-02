import QtQuick
import Quickshell
import "../../../"
import "../../../theme"
import "../../"
import "../../../components/config"
import "../../../bar/plates.js" as Plates

// Config → Layout & Behavior
//   • Bar & frame visibility
//   • Motion — reduce-motion + animation speed
//   • Spacing — element gap / screen-edge exclusion
//   • Dashboard & popup dimensions
// Every control writes through SettingsService.set(key, value) → persisted +
// reflowed live via Metrics.
CfgScroll {
    id: root
    readonly property ThemeSet theme: ThemeSet { scale: Theme.factorForSize(Screen.width, Screen.height) }   // P1-040: this output's sizes


    lifecycle: "live"
    lifecycleError: SettingsService.lastError

    // What the new bar takes for itself: less than that cannot be kept free.
    readonly property int barTakes: SettingsLook.on ? Plates.style(SettingsService.barStyle, SettingsService.barShape).bar : 0
    readonly property int edgeGap:  Math.max(root.barTakes, SettingsService.exclusionGap)

    // ── Display scaling ───────────────────────────────────────────────────────
    CfgSection {
        title: SettingsLook.pick("Size of the Shell", "Display scaling")
        first: true

        CfgRow {
            resettable: typeof SettingsService.isDefault === "function" && !SettingsService.isDefault("scaleMode")
            onResetClicked: SettingsService.reset("scaleMode")
            label:       SettingsLook.pick("Scaling", "Mode")
            description: SettingsLook.on ? (SettingsService.scaleMode === "auto"
                             ? "Follows the size of the screen. Now " + theme.scale.toFixed(2) + "×." : "You choose the size.")
                         : SettingsService.scaleMode === "auto"
                             ? "From the screen size — currently ×" + theme.scale.toFixed(2)
                             : "Fixed factor"
            CfgSegmented {
                options: [
                    { value: "auto",   label: SettingsLook.pick("Automatic", "Auto") },
                    { value: "manual", label: "Manual" }
                ]
                value: SettingsService.scaleMode
                onSelected: function(v) { SettingsService.set("scaleMode", v) }
            }
        }

        CfgRow {
            resettable: typeof SettingsService.isDefault === "function" && !SettingsService.isDefault("scaleManual")
            onResetClicked: SettingsService.reset("scaleManual")
            label:       SettingsLook.pick("Size", "Factor")
            description: {
                const s = Metrics.referenceScreen
                const cap = s ? OutputScale.maxFor(s.width, s.height) : 0
                if (SettingsLook.on)
                    return cap <= 0 ? "" : SettingsService.scaleManual > cap + 0.001
                        ? "Held at " + cap.toFixed(2) + "× on " + s.name + ". Larger would not fit the dashboard."
                        : "Up to " + cap.toFixed(2) + "× fits " + s.name + "."
                return (cap > 0 && SettingsService.scaleManual > cap + 0.001)
                    ? "Held to " + cap.toFixed(2) + "× on " + s.name + ": larger would not fit the dashboard and settings"
                    : "Only used in Manual mode" + (cap > 0 ? " · up to " + cap.toFixed(2) + "× fits " + s.name : "")
            }
            shown:       SettingsService.scaleMode === "manual"
            CfgSlider {
                value:  SettingsService.scaleManual
                from:   0.5
                to:     3.0
                step:   0.05
                suffix: "×"
                format: SettingsLook.on ? v => v.toFixed(2) + "×" : null
                onMoved: function(v) { SettingsService.set("scaleManual", v) }
            }
        }

        // Metrics and Theme are QML singletons read directly by most of the
        // shell, so the scale is necessarily one process-wide value. What can be
        // chosen is WHICH output derives it — the point of this control on a
        // mixed-resolution desk.
        CfgRow {
            resettable: typeof SettingsService.isDefault === "function" && !SettingsService.isDefault("scaleScreen")
            onResetClicked: SettingsService.reset("scaleScreen")
            label:       SettingsLook.pick("Measure from", "Scale from")
            description: SettingsLook.on
                ? (SettingsService.scaleScreen !== "" ? "This screen decides the size."
                   : "The tallest screen decides" + (Metrics.referenceScreen ? ", now " + Metrics.referenceScreen.name : "") + ".")
                : SettingsService.scaleScreen === ""
                             ? "Tallest screen (" + (Metrics.referenceScreen ? Metrics.referenceScreen.name : "—")
                               + ", " + Metrics.referenceHeight + "px)"
                             : SettingsService.scaleScreen
            shown:       SettingsService.scaleMode === "auto" && Quickshell.screens.length > 1
            CfgSegmented {
                options: {
                    const out = [{ value: "", label: SettingsLook.pick("Automatic", "Auto") }]
                    for (const s of Quickshell.screens)
                        out.push({ value: s.name, label: s.name })
                    return out
                }
                value: SettingsService.scaleScreen
                onSelected: function(v) { SettingsService.set("scaleScreen", v) }
            }
        }
    }

    // ── Bar & Frame ───────────────────────────────────────────────────────────
    CfgSection {
        title: SettingsLook.pick("Top bar", "Bar & Frame")

        // The readouts beside the volume and battery icons. Off, each still
        // slides out while the pointer is over its icon.
        CfgRow {
            resettable: typeof SettingsService.isDefault === "function" && !SettingsService.isDefault("showVolumePercent")
            onResetClicked: SettingsService.reset("showVolumePercent")
            label:       "Volume percentage"
            description: SettingsService.showVolumePercent ? SettingsLook.pick("Always shown beside the icon.", "Always shown beside the volume icon")
                                                           : SettingsLook.pick("Shown while you point at the icon.", "Shown while you point at the volume icon")
            CfgSwitch {
                checked:   SettingsService.showVolumePercent
                onToggled: function(v) { SettingsService.set("showVolumePercent", v) }
            }
        }
        CfgRow {
            resettable: typeof SettingsService.isDefault === "function" && !SettingsService.isDefault("showBatteryPercent")
            onResetClicked: SettingsService.reset("showBatteryPercent")
            label:       "Battery percentage"
            description: SettingsService.showBatteryPercent ? SettingsLook.pick("Always shown beside the icon.", "Always shown beside the battery icon")
                                                            : SettingsLook.pick("Shown while you point at the icon.", "Shown while you point at the battery icon")
            CfgSwitch {
                checked:   SettingsService.showBatteryPercent
                onToggled: function(v) { SettingsService.set("showBatteryPercent", v) }
            }
        }
    }

    // ── Clock ─────────────────────────────────────────────────────────────────
    // One setting for every clock the shell draws: the bar, the lock screen,
    // the dashboard and a notification's time (Time.clock / Time.use24h).
    CfgSection {
        title: "Clock"

        CfgRow {
            resettable: typeof SettingsService.isDefault === "function" && !SettingsService.isDefault("clockFormat")
            onResetClicked: SettingsService.reset("clockFormat")
            label:       "Time format"
            description: "Now " + Time.clock(false)
            CfgSegmented {
                options: [
                    { value: "system", label: "System (" + (Time.localeIs12h ? "12 h" : "24 h") + ")" },
                    { value: "12",     label: "12-hour" },
                    { value: "24",     label: "24-hour" }
                ]
                value:      SettingsService.clockFormat
                onSelected: function(v) { SettingsService.set("clockFormat", v) }
            }
        }
        // The bar clock's extras. A click on the bar clock opens the calendar.
        CfgRow {
            resettable: typeof SettingsService.isDefault === "function" && !SettingsService.isDefault("clockSeconds")
            onResetClicked: SettingsService.reset("clockSeconds")
            label:       SettingsLook.pick("Show seconds", "Seconds in the bar")
            description: SettingsLook.pick("", "Show seconds on the bar clock")
            CfgSwitch {
                checked:   SettingsService.clockSeconds
                onToggled: function(v) { SettingsService.set("clockSeconds", v) }
            }
        }
        CfgRow {
            resettable: typeof SettingsService.isDefault === "function" && !SettingsService.isDefault("clockShowDate")
            onResetClicked: SettingsService.reset("clockShowDate")
            label:       SettingsLook.pick("Show the date", "Date in the bar")
            description: SettingsLook.pick("In front of the time.", "Show the date before the time on the bar clock")
            CfgSwitch {
                checked:   SettingsService.clockShowDate
                onToggled: function(v) { SettingsService.set("clockShowDate", v) }
            }
        }
    }

    // ── Motion ────────────────────────────────────────────────────────────────
    CfgSection {
        title: "Motion"

        CfgRow {
            resettable: typeof SettingsService.isDefault === "function" && !SettingsService.isDefault("reduceMotion")
            onResetClicked: SettingsService.reset("reduceMotion")
            label:       "Reduce motion"
            description: SettingsLook.on ? "Nothing slides, grows or changes shape. Short fades stay, so you still see what changed."
                       : "Removes movement, morphing and scaling everywhere in the shell. " +
                         "Short fades stay, so a change is still visible."
            CfgSwitch {
                checked:   SettingsService.reduceMotion
                onToggled: function(v) { SettingsService.set("reduceMotion", v) }
            }
        }
        CfgRow {
            resettable: typeof SettingsService.isDefault === "function" && !SettingsService.isDefault("motionSpeed")
            onResetClicked: SettingsService.reset("motionSpeed")
            label:       SettingsLook.pick("Speed", "Motion speed")
            description: SettingsLook.pick("How quickly things open, close and move.", "How quickly surfaces open, close and move")
            CfgSegmented {
                options: [
                    { value: "snappy",   label: "Snappy"   },
                    { value: "balanced", label: "Balanced" },
                    { value: "relaxed",  label: "Relaxed"  }
                ]
                value:      SettingsService.motionSpeed
                onSelected: function(v) { SettingsService.set("motionSpeed", v) }
            }
        }
        CfgRow {
            resettable: typeof SettingsService.isDefault === "function" && !SettingsService.isDefault("motionScale")
            onResetClicked: SettingsService.reset("motionScale")
            label:       SettingsLook.pick("Fine-tune the duration", "Duration scale")
            description: SettingsLook.on ? "On top of the speed. 0% turns movement off."
                       : "Advanced. Multiplies every duration on top of the speed " +
                         "above; 0% turns animation off entirely."
            CfgSlider {
                from: 0; to: 250; step: 5; suffix: "%"
                value:   Math.round(SettingsService.motionScale * 100)
                onMoved: function(v) { SettingsService.set("motionScale", v / 100) }
            }
        }
    }

    // ── Spacing ───────────────────────────────────────────────────────────────
    CfgSection {
        title: "Spacing"

        // Two windows with this much room round them.
        Loader {
            active: SettingsLook.on
            visible: active
            width: parent.width
            height: theme.px(132 + 32)
            sourceComponent: Item {
                LookPicture {
                    id: desk
                    y: theme.px(16)
                    readonly property real gap: theme.px(SettingsService.spacing)
                    readonly property real above: theme.px(root.edgeGap + 8)
                    Repeater {
                        model: 2
                        delegate: Rectangle {
                            required property int index
                            width: desk.width / 2 - desk.gap * 1.5
                            x: index === 0 ? desk.gap : desk.width / 2 + desk.gap / 2
                            y: desk.above
                            height: desk.height
                            radius: theme.px(9)
                            color: index === 0 ? SettingsLook.card : Theme.textPrimary
                        }
                    }
                }
            }
        }

        CfgRow {
            resettable: typeof SettingsService.isDefault === "function" && !SettingsService.isDefault("spacing")
            onResetClicked: SettingsService.reset("spacing")
            label: SettingsLook.pick("Gap between windows", "Element gap")
            CfgSlider {
                from: 0; to: 40; step: 1; suffix: SettingsLook.pick(" px", "px")
                value:   SettingsService.spacing
                onMoved: function(v) { SettingsService.set("spacing", v) }
            }
        }
        CfgRow {
            resettable: typeof SettingsService.isDefault === "function" && !SettingsService.isDefault("exclusionGap")
            onResetClicked: SettingsService.reset("exclusionGap")
            label:       SettingsLook.pick("Space at the screen edge", "Screen edge gap")
            description: SettingsLook.pick("Kept free for the bar, which takes " + root.barTakes + " px itself.", "Reserved space at the screen edges")
            CfgSlider {
                from: root.barTakes; to: 80; step: 1; suffix: SettingsLook.pick(" px", "px")
                value:   root.edgeGap
                onMoved: function(v) { SettingsService.set("exclusionGap", v) }
            }
        }
    }

    // ── Dashboard & Popups ────────────────────────────────────────────────────
    CfgSection {
        title: SettingsLook.pick("Panel sizes", "Dashboard & Popups")

        CfgRow {
            resettable: typeof SettingsService.isDefault === "function" && !SettingsService.isDefault("dashboardHeight")
            onResetClicked: SettingsService.reset("dashboardHeight")
            label: "Dashboard height"
            CfgSlider {
                from: 360; to: 900; step: 10; suffix: SettingsLook.pick(" px", "px")
                value:   SettingsService.dashboardHeight
                onMoved: function(v) { SettingsService.set("dashboardHeight", v) }
            }
        }
        CfgRow {
            resettable: typeof SettingsService.isDefault === "function" && !SettingsService.isDefault("notificationsWidth")
            onResetClicked: SettingsService.reset("notificationsWidth")
            label: "Notifications width"
            CfgSlider {
                from: 280; to: 640; step: 10; suffix: SettingsLook.pick(" px", "px")
                value:   SettingsService.notificationsWidth
                onMoved: function(v) { SettingsService.set("notificationsWidth", v) }
            }
        }
    }

    // ── Reset ─────────────────────────────────────────────────────────────────
    // ── Notifications ─────────────────────────────────────────────────────────
    // Here rather than under Data & Storage, where it sat between the
    // clipboard and screen-recording audio: both rows are the shell's own
    // behaviour, and in Rime Settings (the standalone app, which does not show
    // this page) they acted on that app's process, not on the shell.
    CfgSection {
        title: "Notifications"

        CfgRow {
            visible:     SettingsLook.on
            label:       "Do not disturb"
            description: "New notifications arrive silently."
            CfgSwitch {
                checked: ShellState.dnd
                onToggled: function(v) { ShellState.dnd = v }
            }
        }
        CfgRow {
            label:       SettingsLook.pick("History", "Stored")
            description: !SettingsLook.on ? NotificationService.count + " in history"
                       : NotificationService.count === 0 ? "Empty"
                       : NotificationService.count + (NotificationService.count === 1 ? " notification kept" : " notifications kept")
            CfgButton {
                label:   "Clear all"
                enabled: !SettingsLook.on || NotificationService.count > 0
                onClicked: NotificationService.dismissAll()
            }
        }
        CfgRow {
            visible:     !SettingsLook.on
            label:       "Do Not Disturb"
            description: "Silence incoming notifications"
            CfgSwitch {
                checked: ShellState.dnd
                onToggled: function(v) { ShellState.dnd = v }
            }
        }
    }

    CfgSection {
        title: SettingsLook.pick("Defaults", "Reset")

        CfgRow {
            label:       SettingsLook.pick("Reset this page", "Layout & behaviour")
            description: SettingsLook.on ? "Motion, spacing and panel sizes go back to how Rime ships them. Scaling stays."
                       : "Return every slider and toggle on this page to the " +
                         "shipped default. Scaling is not touched."
            CfgButton {
                label: "Reset"
                icon:  "↺"
                art:   "undo"
                enabled: !SettingsLook.on || SettingsService.reduceMotion || SettingsService.motionSpeed !== "balanced"
                      || Math.abs(SettingsService.motionScale - 1) > 0.001 || SettingsService.spacing !== 10
                      || SettingsService.exclusionGap !== 34 || SettingsService.dashboardHeight !== 520
                      || SettingsService.notificationsWidth !== 400
                onClicked: {
                    SettingsService.set("reduceMotion",       false)
                    SettingsService.set("motionSpeed",        "balanced")
                    SettingsService.set("motionScale",        1.0)
                    SettingsService.set("spacing",            10)
                    SettingsService.set("exclusionGap",       34)
                    SettingsService.set("dashboardHeight",    520)
                    SettingsService.set("notificationsWidth", 400)
                }
            }
        }
    }

    Item { visible: !SettingsLook.on; width: parent.width; height: 10 }
}
