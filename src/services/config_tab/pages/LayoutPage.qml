import QtQuick
import Quickshell
import "../../../"
import "../../../theme"
import "../../"
import "../../../components/config"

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

    // ── Declutter ─────────────────────────────────────────────────────────────
    // First, because it changes more of the shell than anything below it.
    // SettingsService.declutterShell says what it hides; nothing it hides
    // loses its keybind or its IPC target.
    CfgSection {
        title: "Declutter"
        first: true

        CfgRow {
            objectName:  "declutterRow"
            label:       "Declutter shell"
            description: "Fewer tiles, tabs and settings pages on show; everything else one click or key away"
            CfgSwitch {
                checked:   SettingsService.declutterShell   // declutter-route: the-setting
                onToggled: function(v) { SettingsService.set("declutterShell", v) }
            }
        }
    }

    // ── Display scaling ───────────────────────────────────────────────────────
    CfgSection {
        title: "Display scaling"

        CfgRow {
            label:       "Mode"
            description: SettingsService.scaleMode === "auto"
                             ? "From the screen size — currently ×" + theme.scale.toFixed(2)
                             : "Fixed factor"
            CfgSegmented {
                options: [
                    { value: "auto",   label: "Auto"   },
                    { value: "manual", label: "Manual" }
                ]
                value: SettingsService.scaleMode
                onSelected: function(v) { SettingsService.set("scaleMode", v) }
            }
        }

        CfgRow {
            label:       "Factor"
            description: {
                const s = Metrics.referenceScreen
                const cap = s ? OutputScale.maxFor(s.width, s.height) : 0
                return (cap > 0 && SettingsService.scaleManual > cap + 0.001)
                    ? "Held to " + cap.toFixed(2) + "× on " + s.name + ": larger would not fit the dashboard and settings"
                    : "Only used in Manual mode" + (cap > 0 ? " · up to " + cap.toFixed(2) + "× fits " + s.name : "")
            }
            visible:     SettingsService.scaleMode === "manual"
            CfgSlider {
                value:  SettingsService.scaleManual
                from:   0.5
                to:     3.0
                step:   0.05
                suffix: "×"
                onMoved: function(v) { SettingsService.set("scaleManual", v) }
            }
        }

        // Metrics and Theme are QML singletons read directly by most of the
        // shell, so the scale is necessarily one process-wide value. What can be
        // chosen is WHICH output derives it — the point of this control on a
        // mixed-resolution desk.
        CfgRow {
            label:       "Scale from"
            description: SettingsService.scaleScreen === ""
                             ? "Tallest screen (" + (Metrics.referenceScreen ? Metrics.referenceScreen.name : "—")
                               + ", " + Metrics.referenceHeight + "px)"
                             : SettingsService.scaleScreen
            visible:     SettingsService.scaleMode === "auto" && Quickshell.screens.length > 1
            CfgSegmented {
                options: {
                    const out = [{ value: "", label: "Auto" }]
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
        title: "Bar & Frame"

        // The readouts beside the volume and battery icons. Off, each still
        // slides out while the pointer is over its icon.
        CfgRow {
            label:       "Volume percentage"
            description: SettingsService.showVolumePercent ? "Always shown beside the volume icon"
                                                           : "Shown while you point at the volume icon"
            CfgSwitch {
                checked:   SettingsService.showVolumePercent
                onToggled: function(v) { SettingsService.set("showVolumePercent", v) }
            }
        }
        CfgRow {
            label:       "Battery percentage"
            description: SettingsService.showBatteryPercent ? "Always shown beside the battery icon"
                                                            : "Shown while you point at the battery icon"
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
            label:       "Seconds in the bar"
            description: "Show seconds on the bar clock"
            CfgSwitch {
                checked:   SettingsService.clockSeconds
                onToggled: function(v) { SettingsService.set("clockSeconds", v) }
            }
        }
        CfgRow {
            label:       "Date in the bar"
            description: "Show the date before the time on the bar clock"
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
            label:       "Reduce motion"
            description: "Removes movement, morphing and scaling everywhere in the shell. " +
                         "Short fades stay, so a change is still visible."
            CfgSwitch {
                checked:   SettingsService.reduceMotion
                onToggled: function(v) { SettingsService.set("reduceMotion", v) }
            }
        }
        CfgRow {
            label:       "Motion speed"
            description: "How quickly surfaces open, close and move"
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
            label:       "Duration scale"
            description: "Advanced. Multiplies every duration on top of the speed " +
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

        CfgRow {
            label: "Element gap"
            CfgSlider {
                from: 0; to: 40; step: 1; suffix: "px"
                value:   SettingsService.spacing
                onMoved: function(v) { SettingsService.set("spacing", v) }
            }
        }
        CfgRow {
            label:       "Screen edge gap"
            description: "Reserved space at the screen edges"
            CfgSlider {
                from: 0; to: 80; step: 1; suffix: "px"
                value:   SettingsService.exclusionGap
                onMoved: function(v) { SettingsService.set("exclusionGap", v) }
            }
        }
    }

    // ── Dashboard & Popups ────────────────────────────────────────────────────
    CfgSection {
        title: "Dashboard & Popups"

        CfgRow {
            label: "Dashboard height"
            CfgSlider {
                from: 360; to: 900; step: 10; suffix: "px"
                value:   SettingsService.dashboardHeight
                onMoved: function(v) { SettingsService.set("dashboardHeight", v) }
            }
        }
        CfgRow {
            label: "Notifications width"
            CfgSlider {
                from: 280; to: 640; step: 10; suffix: "px"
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
            label:       "Stored"
            description: NotificationService.count + " in history"
            CfgButton {
                label:   "Clear all"
                onClicked: NotificationService.dismissAll()
            }
        }
        CfgRow {
            label:       "Do Not Disturb"
            description: "Silence incoming notifications"
            CfgSwitch {
                checked: ShellState.dnd
                onToggled: function(v) { ShellState.dnd = v }
            }
        }
    }

    CfgSection {
        title: "Reset"

        CfgRow {
            label:       "Layout & behaviour"
            description: "Return every slider and toggle on this page to the " +
                         "shipped default. Scaling is not touched."
            CfgButton {
                label: "Reset"
                icon:  "↺"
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

    Item { width: parent.width; height: 10 }
}
