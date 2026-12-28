import Quickshell
import Quickshell.Io
import QtQuick
import "./src"
import "./src/services"
import "./src/mobile"

// The watch, run for real (tests/run-watch-test.sh stages this file at the repository root and plays rime-watch,
// the apps and the person). It loads what shell-mobile.qml loads for the watch and does what the person says:
// `qs ipc call person <what> <arg>`.
ShellRoot {
    readonly property var _notes: WatchNotes

    IpcHandler {
        target: "person"
        function dnd(on: bool): void { ShellState.dnd = on }
        function find(on: bool): void { WatchService.find(on) }
        function pair(): void { WatchService.pair() }
        function confirm(ok: bool): void { WatchService.confirm(ok) }
        function status(): string {
            const w = WatchService
            return JSON.stringify({
                available: w.available, paired: w.paired, connected: w.connected, name: w.name, battery: w.battery,
                pairing: w.pairing, code: w.pairingCode, dnd: ShellState.dnd,
                cards: NotificationService.list.map(n => n.summary),
            })
        }
    }
}
