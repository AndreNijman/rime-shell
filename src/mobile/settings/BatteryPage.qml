import QtQuick
import Quickshell.Services.UPower
import "../"
import "../../"
import "../../components"
import "../../services"
import "pages.js" as Pages
import "system.js" as Sys

Column {
    id: root
    width: parent ? parent.width : 0
    readonly property var battery: UPower.displayDevice
    ServiceRef { service: PowerProfileService; active: true }

    // The phone can turn this off itself, when a sleep went wrong.
    property var sleep: null
    property string sleepWrong: ""
    Ask { id: askSleep; onAnswered: (code, out) => root.sleep = Sys.sleep(out, code) }
    Ask {
        id: setSleep
        onAnswered: (code, out) => { if (code === 0) root.sleep = Sys.sleep(out, code); else root.sleepWrong = "Sleeping did not change" }
    }
    Component.onCompleted: askSleep.ask(["rime-power", "sleep"])

    SetNote { visible: !PhoneBattery.present; text: "Rime found no battery in this phone." }
    SetFigure {
        visible: PhoneBattery.present
        value: PhoneBattery.percent
        readonly property int minutes: Math.round((PhoneBattery.plugged ? root.battery.timeToFull : root.battery.timeToEmpty) / 60)
        // Hardly drawing anything, it promises days: that is not a forecast.
        readonly property bool known: minutes > 0 && minutes <= 48 * 60
        readonly property string about: "About " + (minutes < 60 ? minutes + " min" : minutes < 90 ? "1 hour" : Math.round(minutes / 60) + " hours")
        head: PhoneBattery.full ? "Full" : PhoneBattery.plugged && !PhoneBattery.charging ? "Plugged in, but running down"
            : PhoneBattery.plugged ? "Charging" : known ? about + " left" : "Per cent charged"
        detail: PhoneBattery.charging && known ? about + " to full" : PhoneBattery.percent <= 15 && !PhoneBattery.plugged ? "Charge it soon" : ""
    }
    SetGroup {
        SetSwitch {
            label: "Battery saver"; detail: "60 Hz screen, slower processor"
            on: PowerProfileService.current === "power-saver"
            onToggled: PowerProfileService.setProfile(on ? "balanced" : "power-saver")
        }
        SetNote { wrong: true; text: PowerProfileService.error }
        SetRow {
            label: "Screen off after"; end: Pages.seconds(SettingsService.screenTimeout); arrow: true
            onTapped: PhoneSettings.page = "display"
        }
        SetSwitch {
            visible: root.sleep !== null
            label: "Sleep when the screen is off"; detail: root.sleep?.why ?? ""
            on: root.sleep?.on ?? false
            onToggled: if (setSleep.ask(["sudo", "-n", "rime-power", "sleep", on ? "off" : "on"])) root.sleepWrong = ""
        }
        SetNote { wrong: true; text: root.sleepWrong }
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
