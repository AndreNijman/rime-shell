import QtQuick
import QtQuick.Window
import Quickshell
import Quickshell.Io

// An app for the phone suite (run-mobile-shell-test.sh): a coloured page with a
// text field and a password field that writes down what reaches it. Its name is
// its colour, so a screenshot says which one is in front.
ShellRoot {
    id: root
    readonly property string name: Quickshell.env("PROBE_NAME") || "Probe"
    function say(o) { console.info("PROBE " + root.name + " " + JSON.stringify(o)) }

    FloatingWindow {
        id: win
        title: root.name
        implicitWidth: 600; implicitHeight: 600
        color: root.name === "Alpha" ? "#205080" : root.name === "Beta" ? "#806020" : "#406040"
        onWidthChanged: size.restart()
        onHeightChanged: size.restart()
        Timer { id: size; interval: 120; running: true; onTriggered: root.say({ size: [win.width, win.height] }) }

        MultiPointTouchArea {
            anchors.fill: parent
            mouseEnabled: false
            onPressed: p => root.say({ touch: [Math.round(p[0].x), Math.round(p[0].y)] })
        }
        Text { x: 40; y: 40; text: root.name; color: "white"; font.pixelSize: 80 }
        Rectangle {
            x: 40; y: 200; width: parent.width - 80; height: 140; color: "white"
            TextInput {
                anchors.fill: parent; anchors.margins: 30
                font.pixelSize: 56
                onTextChanged: root.say({ text: text })
                onActiveFocusChanged: root.say({ field: activeFocus })
                onAccepted: root.say({ enter: text })
                Keys.onPressed: e => { if (e.modifiers & Qt.ControlModifier) root.say({ ctrl: e.key })
                                       if (e.modifiers & Qt.AltModifier && e.key === Qt.Key_Left) root.say({ alt: "left" })
                                        e.accepted = false }
            }
        }
    }
}
