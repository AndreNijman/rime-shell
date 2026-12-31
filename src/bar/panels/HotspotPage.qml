import QtQuick
import "../"
import "../../"
import "../../services/home"
import "../../services/network"

// This computer's own network: on or off (services/home/QuickToggles.qml, as
// the tile in the quick settings), its name and its password.
PanelPage {
    id: root
    QuickToggles { id: quick; onScreen: root.looking }
    HotspotLogic { id: hs; looking: root.looking }
    readonly property bool short_: hs.password.length < 8

    PanelHead {
        width: root.contentWidth
        text: "Hotspot"
        PanelBusy { running: quick.hotspotBusy; anchors.verticalCenter: parent.verticalCenter }
        PanelSwitch {
            label: "Hotspot"; checked: quick.hotspotOn !== quick.hotspotBusy; interactive: !quick.hotspotBusy
            anchors.verticalCenter: parent.verticalCenter
            onToggled: quick._hotspotToggle()
        }
    }
    BarCard {
        width: root.contentWidth
        gap: root.theme.px(8)
        component Line: Item {
            id: line
            property string name: ""
            default property alias field: slot.data
            width: parent.width; height: root.theme.px(32)
            BarText { height: parent.height; k: root.theme.scale; text: line.name; color: Theme.textSecondary; font.weight: Font.Normal }
            Item { id: slot; x: root.theme.px(84); width: parent.width - x; height: parent.height }
        }
        Line {
            name: "Name"
            PanelField { id: ssid; width: parent.width; label: "Hotspot name"; hint: ""; maximumLength: 32; text: hs.ssid; onEdited: t => { hs.ssid = t; hs.dirty = true }; onAccepted: save.activated() }
        }
        Line {
            name: "Password"
            PanelField { width: parent.width; label: "Hotspot password"; hint: ""; secret: true; maximumLength: 63; text: hs.password; onEdited: t => { hs.password = t; hs.dirty = true }; onAccepted: save.activated() }
        }
        PanelButton {
            id: save
            visible: hs.dirty
            anchors.right: parent.right
            text: "Save"; label: "Save hotspot settings"; tone: "go"
            interactive: !root.short_ && hs.ssid !== ""
            onActivated: { if (!hs.dirty || !save.interactive) return; hs.save(); ssid.focusIt() }
        }
    }
    PanelNote {
        width: root.contentWidth
        warns: ["Not on ethernet", "Ethernet lost", "Failed", "No Wi-Fi device"].includes(quick.hotspotLabel) || hs.dirty && root.short_
        text: quick.hotspotLabel === "Not on ethernet" ? "Connect a network cable first."
            : quick.hotspotLabel === "Ethernet lost" ? "The cable was unplugged, so the hotspot stopped."
            : quick.hotspotLabel === "No Wi-Fi device" ? "No Wi-Fi adapter found."
            : quick.hotspotLabel === "Failed" ? "The hotspot did not start."
            : hs.dirty && root.short_ ? "The password needs at least 8 characters."
            : "Shares a wired connection over Wi-Fi."
    }
}
