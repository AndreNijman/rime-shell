import QtQuick
import "../"
import "../../"
import "../../apps/kit"
import "../../services/earbuds/earbuds.js" as Buds

// Ten gains as upright bars, -6 to 6 dB. `picked` comes when the finger lifts.
Item {
    id: root
    readonly property ThemeSet theme: Phone.theme
    property var gains: []
    signal picked(var gains)
    property var _held: null
    readonly property var shown: root._held ?? root.gains
    onGainsChanged: root._held = null

    width: parent ? parent.width : 0
    height: root.theme.px(202)
    opacity: root.enabled ? 1 : 0.4
    Row {
        id: row
        anchors.fill: parent; anchors.bottomMargin: root.theme.px(12)
        Repeater {
            model: Buds.BANDS
            Item {
                id: band
                required property int index
                required property string modelData
                readonly property string label: modelData + " Hz"
                readonly property int gain: root.shown[index] ?? 0
                width: row.width / 10; height: row.height
                Accessible.role: Accessible.Slider
                Accessible.name: label + ", " + Buds.gain(gain) + " decibels"
                Accessible.onIncreaseAction: band.put(band.gain + 1, true)
                Accessible.onDecreaseAction: band.put(band.gain - 1, true)
                function put(g, done) {
                    const all = root.shown.slice()
                    all[band.index] = Math.max(-6, Math.min(6, g))
                    root._held = all
                    if (done) root.picked(all)
                }
                Line { anchors.horizontalCenter: parent.horizontalCenter; text: Buds.gain(band.gain); size: PhoneLook.text.label }
                Rectangle {
                    id: bar
                    anchors { top: parent.top; bottom: parent.bottom; topMargin: root.theme.px(20); bottomMargin: root.theme.px(20); horizontalCenter: parent.horizontalCenter }
                    width: root.theme.px(22); radius: root.theme.px(5); color: PhoneLook.pageHigh
                    Rectangle {
                        anchors.bottom: parent.bottom
                        width: parent.width; height: width + (parent.height - width) * (band.gain + 6) / 12; radius: parent.radius; color: PhoneLook.appAccent
                    }
                }
                Line { anchors { bottom: parent.bottom; horizontalCenter: parent.horizontalCenter } text: band.modelData; size: PhoneLook.text.label; quiet: true }
                MouseArea {
                    anchors.fill: parent; preventStealing: true
                    property real y0: 0
                    property int g0: 0
                    onPressed: m => { y0 = m.y; g0 = band.gain }
                    onPositionChanged: m => band.put(Math.round(g0 + (y0 - m.y) / (bar.height - bar.width) * 12), false)
                    onReleased: if (root._held !== null && band.gain !== g0) root.picked(root._held); else root._held = null
                    onCanceled: root._held = null
                }
            }
        }
    }
}
