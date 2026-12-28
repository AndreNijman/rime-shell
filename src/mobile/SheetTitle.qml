import QtQuick
import "../"

Item {
    id: root
    property var tones: PhoneLook.paper      // or PhoneLook.panel
    property string text: ""
    property bool switchable: false
    property bool on: false
    signal toggled()
    height: Phone.touch
    Text {
        anchors.verticalCenter: parent.verticalCenter
        width: parent.width - (root.switchable ? knob.width : 0); elide: Text.ElideRight
        text: root.text; color: root.tones.ink
        font.family: PhoneLook.font; font.pixelSize: Phone.theme.fs(PhoneLook.text.heading); font.weight: Font.DemiBold
    }
    TouchButton {
        id: knob
        visible: root.switchable
        anchors.right: parent.right
        label: root.on ? "On" : "Off"; name: root.text
        fill: root.on ? root.tones.on : root.tones.off; ink: root.on ? root.tones.inkOn : root.tones.ink
        onTapped: root.toggled()
    }
}
