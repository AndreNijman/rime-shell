import QtQuick
import Quickshell.Services.UPower
import "../services/"
import "../modules/Center/"
import "../components"
import "../components/controls"
import "../nexus"
import "../"

// ─────────────────────────────────────────────────────────────────────────────
// BatteryPane — what the bar's battery icon opens.
//
// A pane of RightPanel (RIGHT_POUR), beside the network panel, the
// notification centre and audio: the panel draws the body and reveals this at
// its finished layout. The icon used to do nothing on a click, so the only
// readout was a percentage on hover and the only way to the charge limit was
// Settings → Power.
//
//   the level     percentage and what the battery is doing, with the time
//                 UPower estimates to empty or to full when it has one
//   the profile   the same PowerPanel the Dashboard's System tab shows; the
//                 service is held only while this pane is on screen
//   the limit     a link to Settings → Power, where the charge limit lives
//                 (rimed's, read and written there and nowhere else)
// ─────────────────────────────────────────────────────────────────────────────
Item {
    id: root
    required property ThemeSet theme
    // True while the pane is the one on screen and its surface is up.
    property bool onScreen: false

    readonly property var bat: UPower.displayDevice
    readonly property bool ready: root.bat && root.bat.ready
    readonly property int pct: root.ready ? Math.round(root.bat.percentage * 100) : 0
    readonly property int state: root.ready ? root.bat.state : UPowerDeviceState.Unknown

    // "3 h 20 min", "45 min", or "" when UPower has no estimate (0).
    function _span(s) {
        if (!s || s <= 0) return ""
        const m = Math.round(s / 60)
        const h = Math.floor(m / 60)
        const r = m % 60
        if (h <= 0) return r + " min"
        return r === 0 ? h + " h" : h + " h " + r + " min"
    }
    readonly property string statusText: {
        if (!root.ready) return "No battery information"
        switch (root.state) {
        case UPowerDeviceState.FullyCharged:
            return "Fully charged"
        case UPowerDeviceState.Charging: {
            const t = root._span(root.bat.timeToFull)
            return t !== "" ? "Charging, full in " + t : "Charging"
        }
        case UPowerDeviceState.PendingCharge:
            return "Plugged in, not charging"
        case UPowerDeviceState.Discharging: {
            const t = root._span(root.bat.timeToEmpty)
            return t !== "" ? "On battery, " + t + " left" : "On battery"
        }
        default:
            return "On battery"
        }
    }

    ServiceRef {
        service: PowerProfileService
        active: root.onScreen
    }

    implicitHeight: col.implicitHeight
    readonly property int bodyHeight: col.implicitHeight + theme.popupPadding * 2

    Column {
        id: col
        anchors { left: parent.left; right: parent.right; top: parent.top }
        spacing: theme.spaceM

        SectionLabel { text: "Battery"; width: parent.width }

        Row {
            width: parent.width
            spacing: theme.spaceS
            Text {
                objectName: "batteryPercent"
                anchors.baseline: statusLine.baseline
                text: root.ready ? root.pct + "%" : "–"
                color: Theme.textPrimary
                font.pixelSize: theme.fs(26)
                font.weight: Font.DemiBold
                font.features: { "tnum": 1 }
            }
            Text {
                id: statusLine
                objectName: "batteryStatus"
                anchors.verticalCenter: parent.verticalCenter
                width: parent.width - x
                text: root.statusText
                color: Theme.textSecondary
                font.pixelSize: theme.typeBodySmall
                wrapMode: Text.WordWrap
            }
        }

        PowerPanel {
            width: parent.width
            powerProfileService: PowerProfileService
        }

        // The charge limit is rimed's and lives on one page; this is the way
        // there, not a second copy of the control.
        RimePressable {
            id: limitLink
            objectName: "batteryChargeLimitLink"
            width: parent.width
            height: theme.controlComfortable
            radius: theme.radiusM
            Accessible.role: Accessible.Link
            Accessible.name: "Charge limit and power settings"
            onActivated: {
                const screen = Popups.dashboardScreen !== "" ? Popups.dashboardScreen : IpcManager.focusedScreenName()
                Popups.closeAll()
                NexusState.openAt("power", screen)
            }
            Rectangle {
                anchors.fill: parent; radius: parent.radius
                color: limitLink.tint(Theme.surfaceOverlay)
            }
            Text {
                anchors { left: parent.left; leftMargin: theme.px(12); verticalCenter: parent.verticalCenter }
                text: "Charge limit and power settings"
                color: Theme.textPrimary
                font.pixelSize: theme.typeBodySmall
            }
            Text {
                anchors { right: parent.right; rightMargin: theme.px(12); verticalCenter: parent.verticalCenter }
                text: "›"
                color: Theme.textSecondary
                font.pixelSize: theme.fs(16)
            }
            RimeFocusRing { target: limitLink }
        }
    }
}
