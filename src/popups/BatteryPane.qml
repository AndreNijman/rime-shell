import QtQuick
import "../services/"
import "../services/system"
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
    // The output of the bar this pane belongs to (RightPanel sets it). The
    // charge-limit link opens Settings here, on the screen that was clicked,
    // not on whichever screen last held the Dashboard.
    property string screenName: ""

    BatteryReadout { id: readout }
    readonly property bool ready: readout.ready
    readonly property int pct: readout.pct
    readonly property string statusText: readout.statusText
    function statusFor(st) { return readout.statusFor(st) }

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
                const screen = root.screenName !== "" ? root.screenName : IpcManager.focusedScreenName()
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
