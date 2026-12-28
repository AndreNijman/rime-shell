import QtQuick
import Quickshell
import "../"

// Lock, restart, power off. The last two ask once more in place.
Column {
    id: root
    property string sure: ""
    spacing: Phone.theme.px(4)
    function run(verb) {
        if (root.sure !== verb) { root.sure = verb; return }
        MobileState.closeSheet()
        Quickshell.execDetached(["bash", Quickshell.shellDir + "/src/scripts/PowerControl.sh", verb])
    }
    SheetTitle { tones: PhoneLook.panel; width: parent.width; text: "Power" }
    SheetRow { tones: PhoneLook.panel; width: parent.width; glyph: "󰌾"; label: "Lock"; onTapped: { MobileState.closeSheet(); LockState.lock() } }
    SheetRow {
        tones: PhoneLook.panel
        width: parent.width; glyph: "󰜉"; label: root.sure === "reboot" ? "Tap again to restart" : "Restart"
        ink: root.sure === "reboot" ? Theme.danger : PhoneLook.panel.ink; onTapped: root.run("reboot")
    }
    SheetRow {
        tones: PhoneLook.panel
        width: parent.width; glyph: "󰐥"; label: root.sure === "shutdown" ? "Tap again to power off" : "Power off"
        ink: root.sure === "shutdown" ? Theme.danger : PhoneLook.panel.ink; onTapped: root.run("shutdown")
    }
}
