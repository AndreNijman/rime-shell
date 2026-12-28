import QtQuick
import Quickshell.Services.UPower
import "../"
import "../../"
import "../../components"
import "../../services"
import "pages.js" as Pages

Column {
    id: root
    width: parent ? parent.width : 0
    readonly property var battery: UPower.displayDevice
    ServiceRef { service: PowerProfileService; active: true }

    SetNote { visible: !PhoneBattery.present; text: "Rime found no battery in this phone." }
    SetFigure {
        visible: PhoneBattery.present
        value: PhoneBattery.percent; of: "% charged"; low: PhoneBattery.percent <= 15 && !PhoneBattery.plugged
        detail: {
            if (PhoneBattery.full) return "Full"
            if (PhoneBattery.plugged && !PhoneBattery.charging) return "Plugged in, but running down"
            const m = Math.round((PhoneBattery.plugged ? root.battery.timeToFull : root.battery.timeToEmpty) / 60)
            // Hardly drawing anything, it promises days: that is not a forecast.
            if (m <= 0 || m > 48 * 60) return PhoneBattery.plugged ? "Charging" : ""
            return "About " + (m < 60 ? m + " min" : Math.round(m / 60) + " h") + (PhoneBattery.plugged ? " to full" : " left")
        }
    }
    SetMeter { visible: PhoneBattery.present; value: PhoneBattery.percent / 100 }
    SetGroup {
        SetSwitch {
            label: "Battery saver"; detail: "A calmer screen and a slower processor"
            on: PowerProfileService.current === "power-saver"
            onToggled: PowerProfileService.setProfile(on ? "balanced" : "power-saver")
        }
        SetNote { wrong: true; text: PowerProfileService.error }
        SetRow {
            label: "Screen off after"; end: Pages.seconds(SettingsService.screenTimeout); arrow: true
            onTapped: PhoneSettings.page = "display"
        }
    }
    SetGroup {
        title: "Now"; visible: PhoneBattery.present
        SetRow {
            readonly property real watts: Math.abs(root.battery?.changeRate ?? 0)
            visible: watts >= 0.05
            tappable: false; label: PhoneBattery.charging ? "Charging at" : "Using"; end: watts.toFixed(1) + " W"
        }
        SetRow {
            visible: root.battery !== null && root.battery.healthSupported
            tappable: false; label: "Battery health"; end: visible ? Math.round(root.battery.healthPercentage) + "% of new" : ""
        }
    }
}
