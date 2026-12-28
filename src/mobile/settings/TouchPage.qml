import QtQuick
import "../"
import "../../"
import "../../services"

// What the shell reads for its gestures and its motion. A setting is here only
// once something reads it.
Column {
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
