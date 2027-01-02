import QtQuick
import Quickshell
import Quickshell.Io
import "./src"
import "./src/services"
import QtQuick.Window

// tests/run-guard-test.sh: one field of each kind, under the Shell's own guard.
ShellRoot {
    GuardLoader { id: guard }
    Component.onCompleted: guard.start()
    FloatingWindow {
        implicitWidth: 400; implicitHeight: 300
        Column {
            anchors.fill: parent
            TextInput { id: plain;  width: 300; height: 40; Accessible.name: "plain" }
            TextInput { id: secret; width: 300; height: 40; Accessible.name: "secret"; echoMode: TextInput.Password }
            TextInput { id: shown;  width: 300; height: 40; Accessible.name: "shown"; echoMode: TextInput.Password }
            TextInput { id: code;   width: 300; height: 40; Accessible.name: "code"; inputMethodHints: Qt.ImhSensitiveData }
        }
    }
    // Two windows for the redirect: whichever has the keyboard, the other one
    // is made the lock's.
    FloatingWindow {
        id: second
        visible: false
        implicitWidth: 300; implicitHeight: 100
        Item {
            id: other
            anchors.fill: parent
            TextInput { id: lockfield; anchors.fill: parent; focus: true; echoMode: TextInput.Password }
        }
    }
    readonly property var all: ({ plain: plain, secret: secret, shown: shown, code: code, lockfield: lockfield })
    IpcHandler {
        target: "fields"
        function focus(n: string): void { all[n].forceActiveFocus() }
        function read(n: string): string { return all[n].text }
        function clear(n: string): void { all[n].text = "" }
        function put(n: string, t: string): void { all[n].text = t }
        function select(n: string): void { all[n].selectAll() }
        function lock(): string {
            const back = other.Window.active
            LockState.surfaceMade(back ? plain : other)
            LockState.locked = true
            return back ? "plain" : "lockfield"
        }
        function unlock(): void { LockState.locked = false }
        function second(): void { second.visible = true }
        function reveal(): void { shown.echoMode = TextInput.Normal }
    }
}
