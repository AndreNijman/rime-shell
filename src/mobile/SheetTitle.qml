import QtQuick
import "../"

Item {
    id: root
    property string text: ""
    property bool switchable: false
    property bool on: false
    signal toggled()
    height: Phone.touch
    Text {
        anchors.verticalCenter: parent.verticalCenter
        width: parent.width - (root.switchable ? knob.width : 0); elide: Text.ElideRight
        text: root.text; color: Theme.textPrimary
        font.family: PhoneLook.font; font.pixelSize: Phone.theme.fs(21); font.weight: Font.DemiBold
    }
    TouchButton {
        id: knob
        visible: root.switchable
        anchors.right: parent.right
        label: root.on ? "On" : "Off"; name: root.text
        fill: root.on ? Theme.active : Theme.surfaceHigh; ink: root.on ? Theme.onAccent : Theme.textPrimary
        onTapped: root.toggled()
    }
}
