import QtQuick
import "../"
import "../components/controls"
import "icons.js" as Icons

// Volume, brightness and the microphone in the clock's plate, while they change
// (state/OsdState.qml). Laid out at its finished width.
Item {
    id: root
    readonly property ThemeSet theme: ThemeSet { scale: Theme.factorForSize(Screen.width, Screen.height) }
    property bool shown: false
    implicitWidth: root.theme.px(330)
    Accessible.role: Accessible.Indicator
    Accessible.name: ({ volume: "Volume", brightness: "Brightness", mic: "Microphone" })[OsdState.kind] + " " + (OsdState.muted ? "muted" : OsdState.label)

    Row {
        anchors.centerIn: parent
        spacing: root.theme.px(10)
        BarIcon {
            id: icon
            anchors.verticalCenter: parent.verticalCenter
            size: root.theme.px(17)
            name: OsdState.kind === "brightness" ? "sun" : OsdState.kind === "mic" ? "mic" : ""
            Binding on art { when: OsdState.kind === "volume"; value: Icons.volume(OsdState.value > 0.5 ? 2 : OsdState.value > 0 ? 1 : 0, OsdState.muted) }
            color: OsdState.muted ? Theme.textSecondary : Theme.textPrimary
        }
        Rectangle {
            id: track
            anchors.verticalCenter: parent.verticalCenter
            width: root.theme.px(210); height: root.theme.px(5); radius: height / 2
            color: Theme.surfaceSelected
            // Another kind of level is shown where it is, not travelled to.
            property string kind: OsdState.kind
            onKindChanged: Qt.callLater(fill.snap)
            SpringFollower { id: fill; role: "valueFollow"; epsilon: 0.001; live: root.shown; target: OsdState.muted ? 0 : OsdState.value }
            Rectangle {
                width: Math.max(OsdState.muted || OsdState.value <= 0 ? 0 : parent.height, Math.min(1, fill.value) * parent.width)
                height: parent.height; radius: height / 2
                color: Theme.textPrimary
            }
        }
        BarText {
            anchors.verticalCenter: parent.verticalCenter
            k: root.theme.scale
            width: root.theme.px(26)
            horizontalAlignment: Text.AlignRight
            text: OsdState.kind === "mic" ? (OsdState.muted ? "Off" : "On") : OsdState.muted ? "0" : Math.round(OsdState.value * 100)
            font.weight: Font.DemiBold
            color: Theme.textPrimary
        }
    }
}
