import Quickshell
import QtQuick

// The desktop, as far as tests/run-unlock-release-test.sh is concerned: an
// ordinary window with a focused text field, in its OWN process. Every
// character it receives, every Return press and release, and every change of
// its active state is printed with the time.
ShellRoot {
    FloatingWindow {
        id: win
        implicitWidth: 320
        implicitHeight: 160
        visible: true
        color: "white"

        TextInput {
            id: field
            anchors.fill: parent
            focus: true
            onTextChanged: console.warn("PROBE " + Date.now() + " text " + text)
            Keys.onPressed: function(e) {
                if (e.key === Qt.Key_Return || e.key === Qt.Key_Enter)
                    console.warn("PROBE " + Date.now() + " return-press" + (e.isAutoRepeat ? " repeat" : ""))
            }
            Keys.onReleased: function(e) {
                if ((e.key === Qt.Key_Return || e.key === Qt.Key_Enter) && !e.isAutoRepeat)
                    console.warn("PROBE " + Date.now() + " return-release")
            }
        }

        property bool wasActive: false
        Timer {
            interval: 10
            repeat: true
            running: true
            onTriggered: {
                const a = field.Window.active === true
                if (a !== win.wasActive) {
                    win.wasActive = a
                    console.warn("PROBE " + Date.now() + " active " + a)
                }
            }
        }
    }
    Component.onCompleted: console.warn("PROBE " + Date.now() + " up")
}
