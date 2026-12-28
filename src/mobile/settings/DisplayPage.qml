import QtQuick
import "../"
import "../../"
import "../../services"
import "pages.js" as Pages

Column {
    id: root

    SetGroup {
        SetSlider {
            visible: BrightnessService.available
            label: "Brightness"; glyph: "󰃠"; says: Math.round(value * 100) + "%"
            value: Math.sqrt(BrightnessService.value); floor: 0.05     // the panel is linear, the eye is not
            onMoved: v => BrightnessService.set(v * v)
        }
        SetRow { visible: !BrightnessService.available; tappable: false; glyph: "󰃞"; label: "Brightness"; detail: "No backlight found" }
    }
    SetGroup {
        title: "Colour"
        SetSwitch {
            glyph: "󰔎"; label: "Dark theme"; on: WallpaperService.mode === "dark"
            onToggled: WallpaperService.setMode(on ? "light" : "dark")
        }
        SetSwitch {
            glyph: "󰖔"; label: "Night light"; on: CompositorService.nightLightActive
            enabled: CompositorService.nightLightSupported
            detail: !enabled ? "Not available on this system" : CompositorService.nightLightError !== "" ? CompositorService.nightLightError : "Warmer colours in the evening"
            onToggled: CompositorService.setNightLight(!on)
        }
        SetSlider {
            visible: CompositorService.nightLightSupported
            label: "Warmth"; glyph: "󰔏"; says: SettingsService.nightLightTemp + " K"
            // Warmer to the right; 2700 K is as warm as a bulb.
            value: (6500 - SettingsService.nightLightTemp) / 3800
            onMoved: v => CompositorService.setNightLightTemperature(Math.round((6500 - v * 3800) / 100) * 100)
        }
    }
    SetGroup {
        title: "Icons"
        SetChoice {
            label: "App icons"
            value: SettingsService.iconStyle
            options: [{ value: "colour", label: "Their own colours" }, { value: "tinted", label: "Tinted" }]
            onChosen: v => SettingsService.set("iconStyle", v)
        }
    }
    SetGroup {
        title: "Size"
        SetChoice {
            label: "Size of everything in apps"
            value: SettingsService.appScale
            options: [{ value: 2.4, label: "Smaller" }, { value: 2.5, label: "Normal" }, { value: 3.0, label: "Larger" }]
            onChosen: v => SettingsService.set("appScale", v)
        }
        SetNote { wrong: true; text: PhoneScale.problem }
    }
    SetGroup {
        title: "Screen off"
        SetChoice {
            label: "Turn off and lock after"
            detail: "It dims a little before. Keep awake in quick settings stops both."
            value: SettingsService.screenTimeout
            options: [15, 30, 60, 120, 300, 600].map(s => ({ value: s, label: s < 60 ? s + " s" : s / 60 + " min" }))
            onChosen: v => SettingsService.set("screenTimeout", v)
        }
        SetNote { wrong: true; text: PhoneIdle.problem }
    }
}
