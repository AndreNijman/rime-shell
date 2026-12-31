import QtQuick
import Quickshell
import Quickshell.Bluetooth
import Quickshell.Services.UPower
import "../"
import "../../"
import "../../components"
import "../../nexus"
import "../../services"
import "../../services/system"
import "../icons.js" as Icons
import "art.js" as Art

// The battery: how full and for how long, how fast the machine may be, where
// charging stops, and what is left in the devices around it.
BarPanel {
    id: root
    panelWidth: root.theme.px(360)

    BatteryReadout { id: cell }
    ChargeLimit { id: limit }
    ServiceRef { service: PowerProfileService; active: root.shown }
    onOpened: limit.refresh()

    readonly property bool low: cell.pct <= 10 && cell.batState === UPowerDeviceState.Discharging
    readonly property bool filling: cell.batState === UPowerDeviceState.Charging
    readonly property real watts: cell.ready && cell.batState === UPowerDeviceState.Discharging ? Math.round(cell.bat.changeRate) : 0

    // Mice, keyboards, headphones: UPower's, and Bluetooth's where UPower has none.
    readonly property var around: {
        const out = UPower.devices.values.filter(d => d.ready && d.isPresent && !d.isLaptopBattery && !d.powerSupply && d.type !== UPowerDeviceType.LinePower && d.type !== UPowerDeviceType.Battery)
            .map(d => ({ name: d.model || "Device", level: Math.round(d.percentage * 100), kind: d.type }))
        for (const b of Bluetooth.devices.values)
            if (b.connected && b.batteryAvailable && !out.some(o => o.name === b.name))
                out.push({ name: b.name, level: Math.round(b.battery * 100), kind: -1 })
        return out
    }
    function _art(d) {
        const n = d.name.toLowerCase()
        if (d.kind === UPowerDeviceType.Mouse || /mouse|trackball/.test(n)) return Art.ART.mouse
        if (d.kind === UPowerDeviceType.Speakers || /speaker/.test(n)) return Art.ART.speaker
        return Icons.icon(d.kind === UPowerDeviceType.Keyboard || /keyboard|kbd/.test(n) ? "keyboard"
            : d.kind === UPowerDeviceType.GamingInput || /controller|gamepad/.test(n) ? "game"
            : /head|buds|ear|airpod|wf-|wh-/.test(n) || d.kind === UPowerDeviceType.Headset || d.kind === UPowerDeviceType.Headphones ? "headphones"
            : d.kind === UPowerDeviceType.Phone || /phone|pixel|galaxy/.test(n) ? "phone" : "bluetooth")
    }

    PanelHead {
        width: root.contentWidth
        text: "Battery"
        BarText { k: root.k; anchors.verticalCenter: parent.verticalCenter; text: cell.ready ? cell.pct + "%" : "-"; font.pixelSize: root.theme.fs(15); font.weight: Font.DemiBold; color: Theme.textPrimary }
    }
    BarPart {
        width: root.contentWidth
        height: bar.height + root.theme.px(8) + words.implicitHeight
        Rectangle {
            id: bar
            x: root.theme.px(4); width: parent.width - 2 * x
            height: root.theme.px(10); radius: height / 2; color: Theme.surfaceSelected
            Rectangle {
                width: Math.max(height, parent.width * cell.pct / 100); height: parent.height; radius: height / 2
                visible: cell.ready && cell.pct > 0
                color: root.low ? Theme.danger : cell.pct <= 30 && !root.filling ? Theme.warning : Theme.success
            }
        }
        BarText {
            id: words
            x: root.theme.px(4); y: bar.height + root.theme.px(8); width: parent.width - 2 * x
            k: root.k; wrapMode: Text.WordWrap; font.weight: Font.Normal; color: Theme.textSecondary
            text: cell.statusText + (root.watts > 0 ? ", using " + root.watts + " W" : "")
        }
    }

    PanelTabs {
        width: root.contentWidth
        options: PowerProfileService.profiles.filter(p => p.id !== "performance" || PowerProfileService.hasPerformance).reverse()
                    .map(p => ({ key: p.id, label: p.id === "power-saver" ? "Saver" : p.label }))
        current: PowerProfileService.current
        onPicked: id => PowerProfileService.setProfile(id)
    }
    PanelNote {
        width: root.contentWidth
        warns: PowerProfileService.error !== ""
        visible: text !== ""
        text: PowerProfileService.error !== "" ? PowerProfileService.error
            : PowerProfileService.degradation !== "" ? "Performance is limited: " + PowerProfileService.degradation
            : PowerProfileService.holds.map(h => (h.reason || h.applicationId) + " holds " + h.profile).join(". ")
    }

    PanelOption {
        visible: limit.supported
        width: root.contentWidth
        label: "Stop charging at " + (limit.to < 100 ? limit.to : 80) + "%"
        sub: "A battery kept below full lasts more years."
        checked: limit.to < 100
        interactive: !limit.busy
        onToggled: v => limit.set(v ? 80 : 100)
    }
    PanelNote {
        width: root.contentWidth; warns: true
        visible: limit.error !== ""
        text: "The charge limit was not changed: " + limit.error
    }

    PanelList {
        id: list
        visible: root.around.length > 0
        width: root.contentWidth
        most: root.theme.px(208)
        Repeater {
            model: root.around
            PanelRow {
                id: row
                required property var modelData
                width: list.width
                act: false; bare: true
                art: root._art(row.modelData)
                label: row.modelData.name
                spoken: row.label + ", " + row.modelData.level + "%"
                tail: BarText { anchors.verticalCenter: parent.verticalCenter; k: root.k; text: row.modelData.level + "%"; font.weight: Font.DemiBold; color: row.modelData.level <= 15 ? Theme.danger : Theme.textPrimary }
            }
        }
    }
    PanelRow {
        width: root.contentWidth
        icon: "sliders"; label: "Power settings"
        onActivated: { Popups.closeAll(); NexusState.openAt("power", root.screenName) }
    }
}
