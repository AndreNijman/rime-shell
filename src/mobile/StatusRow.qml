import QtQuick
import "../"
import "../services"

// The status bar's contents: the time on the left, what is on or wrong on the
// right, the middle left clear for the camera. Drawn by the bar over an app, by
// the stage over everything else and by the lock screen.
Item {
    id: root

    readonly property ThemeSet theme: Phone.theme
    property bool showClock: true
    property color ink: Theme.textPrimary
    height: Phone.statusHeight

    readonly property bool hasBattery: PhoneBattery.present
    readonly property int percent: PhoneBattery.percent
    readonly property bool charging: PhoneBattery.plugged

    function wifiGlyph(s) { return s > 0.75 ? "󰤨" : s > 0.5 ? "󰤥" : s > 0.25 ? "󰤢" : "󰤟" }

    component Glyph: Text {
        color: root.ink
        font.family: Theme.fontIcon; font.pixelSize: root.theme.fs(16)
        anchors.verticalCenter: parent ? parent.verticalCenter : undefined
    }

    Text {
        visible: root.showClock
        anchors { left: parent.left; leftMargin: root.theme.px(26); verticalCenter: parent.verticalCenter }
        text: Time.clock(false, false)
        color: root.ink
        font.family: PhoneLook.font; font.pixelSize: root.theme.fs(PhoneLook.text.plain); font.weight: Font.DemiBold
        font.features: { "tnum": 1 }
    }
    Row {
        anchors { right: parent.right; rightMargin: root.theme.px(24); verticalCenter: parent.verticalCenter }
        height: parent.height
        spacing: root.theme.px(6)
        Glyph { visible: NotificationService.unread > 0; text: "󰂚" }
        Glyph { visible: ShellState.dnd; text: "󰂛" }
        Glyph { visible: ShellState.airplane; text: "󰀝" }
        Glyph {
            visible: Radios.headset !== null        // something is connected
            text: "󰂯"
        }
        Glyph {
            // On, and on no network: struck through. With no Wi-Fi hardware, nothing.
            visible: Radios.wifiOn && !ShellState.airplane
            text: Radios.network ? root.wifiGlyph(Radios.network.signalStrength) : "󰤭"
        }
        // Its fill is the charge; the number is in it, not beside it.
        Rectangle {
            visible: root.hasBattery
            anchors.verticalCenter: parent.verticalCenter
            width: root.theme.px(29); height: root.theme.px(15); radius: root.theme.px(5)
            color: Qt.alpha(root.ink, 0.45)
            Accessible.role: Accessible.StaticText
            Accessible.name: "Battery " + root.percent + "%" + (root.charging ? ", charging" : "")
            readonly property color full: root.charging ? Theme.success : root.percent <= 15 ? Theme.danger : root.ink
            Item {
                width: Math.round(parent.width * root.percent / 100); height: parent.height; clip: true
                Rectangle { width: root.theme.px(29); height: parent.height; radius: root.theme.px(5); color: parent.parent.full }
            }
            Text {
                anchors.centerIn: parent
                text: root.percent
                color: parent.full.hslLightness > 0.5 ? Theme.fixedDark : Theme.fixedLight
                font.family: PhoneLook.font; font.pixelSize: root.theme.fs(PhoneLook.text.mark); font.weight: Font.ExtraBold; font.features: { "tnum": 1 }
            }
        }
    }
}
