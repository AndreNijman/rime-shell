import QtQuick
import "../../"
import "../../components"
import "../../components/controls"
import "../../nexus"
import "../../services"

// The Dashboard System tab's power profile under Declutter shell: what it is,
// and a press that opens Settings → Power, where it is set. The pills it
// replaces are still in Settings → Power and in the battery pane.
Column {
    id: root
    readonly property ThemeSet theme: ThemeSet { scale: Theme.factorForSize(Screen.width, Screen.height) }

    readonly property string currentLabel: {
        const all = PowerProfileService.profiles
        for (let i = 0; i < all.length; i++)
            if (all[i].id === PowerProfileService.current) return all[i].label
        return "Unknown"
    }

    spacing: theme.spaceS

    SectionLabel { text: "Power profile"; width: parent.width }

    RimePressable {
        id: link
        objectName: "powerProfileLink"
        width: parent.width
        height: theme.controlComfortable
        radius: theme.radiusM
        Accessible.name: "Power profile, " + root.currentLabel + ". Open Settings, Power"
        onActivated: {
            const screen = Popups.dashboardScreen
            Popups.closeAll()
            NexusState.openAt("power", screen)
        }
        Rectangle { anchors.fill: parent; radius: parent.radius; color: link.tint(Theme.surfaceOverlay) }
        Text {
            anchors { left: parent.left; leftMargin: theme.px(12); verticalCenter: parent.verticalCenter }
            text: root.currentLabel
            font.pixelSize: theme.typeBody
            color: Theme.textPrimary
        }
        Text {
            anchors { right: parent.right; rightMargin: theme.px(12); verticalCenter: parent.verticalCenter }
            text: "Settings  󰅂"
            font.pixelSize: theme.typeCaption
            color: Theme.textSecondary
        }
        RimeFocusRing { target: link }
    }
}
