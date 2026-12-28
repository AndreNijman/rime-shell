import QtQuick
import "../"
import "../../"
import "../../services"

// What the shell reads for its gestures and its motion. A setting is here only
// once something reads it.
Column {
    SetGroup {
        title: "Getting around"
        SetChoice {
            label: "Bottom of the screen"; detail: "Buttons do everything the swipes do"
            value: SettingsService.navButtons
            options: [{ value: false, label: "Swipes" }, { value: true, label: "Buttons" }]
            onChosen: v => SettingsService.set("navButtons", v)
        }
    }
    SetGroup {
        title: "Back"
        visible: !SettingsService.navButtons
        SetSwitch {
            glyph: "󰁔"; label: "Swipe in from the left edge"
            on: SettingsService.backLeft
            onToggled: SettingsService.set("backLeft", !on)
        }
        SetSwitch {
            glyph: "󰁍"; label: "Swipe in from the right edge"
            on: SettingsService.backRight
            onToggled: SettingsService.set("backRight", !on)
        }
        SetChoice {
            label: "Width of the edge"; detail: "Wider is easier to catch, but apps get no touches there"
            enabled: SettingsService.backLeft || SettingsService.backRight
            value: SettingsService.backEdge
            options: [{ value: 12, label: "Narrow" }, { value: 20, label: "Medium" }, { value: 32, label: "Wide" }]
            onChosen: v => SettingsService.set("backEdge", v)
        }
    }
    SetGroup {
        title: "Bar"
        visible: !SettingsService.navButtons
        SetChoice {
            label: "Hold the bar for controls"; detail: "Opens them from below"
            columns: 4
            value: SettingsService.pillHoldMs
            options: [{ value: 0, label: "Off" }, { value: 250, label: "Short" }, { value: 350, label: "Normal" }, { value: 600, label: "Long" }]
            onChosen: v => SettingsService.set("pillHoldMs", v)
        }
    }
    SetGroup {
        id: keyboard
        property bool forgotten: false
        title: "Keyboard"
        SetSwitch {
            glyph: "󰌌"; label: "Suggest words"; detail: "Worked out on the phone, and never for passwords"
            on: SettingsService.suggestWords
            onToggled: SettingsService.set("suggestWords", !on)
        }
        SetRow {
            glyph: "󰆴"; label: "Forget my words"
            detail: keyboard.forgotten ? "Forgotten" : "What the keyboard has learned from your typing"
            onTapped: { Suggest.forget(); keyboard.forgotten = true }
        }
    }
    SetGroup {
        title: "Motion"
        SetSwitch {
            glyph: "󰗘"; label: "Reduce motion"; detail: "Panels appear at once, without sliding"
            on: SettingsService.reduceMotion
            onToggled: SettingsService.set("reduceMotion", !on)
        }
        SetChoice {
            label: "Animation speed"; enabled: !SettingsService.reduceMotion
            value: SettingsService.motionSpeed
            options: [{ value: "snappy", label: "Snappy" }, { value: "balanced", label: "Balanced" }, { value: "relaxed", label: "Relaxed" }]
            onChosen: v => SettingsService.set("motionSpeed", v)
        }
    }
}
