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
        function calls(on: bool): void { WatchService.setCalls(on) }
        function media(on: bool): void { WatchService.setMedia(on) }
        function face(id: string): void { WatchService.setFace(id) }
        function set(name: string, value: int): void { WatchService.setSetting(name, value) }
        function pair(): void { WatchService.pair() }
        function confirm(ok: bool): void { WatchService.confirm(ok) }
        function status(): string {
            const w = WatchService
            return JSON.stringify({
                available: w.available, paired: w.paired, connected: w.connected, name: w.name, battery: w.battery,
                notify: w.notify, calls: w.calls, media: w.media,
                faces: w.faces.map(f => f.id), face: w.face, faceShown: w.faceShown, changing: w.faceChanging,
                settings: w.settings,
                pairing: w.pairing, code: w.pairingCode, dnd: ShellState.dnd,
                cards: NotificationService.list.map(n => n.summary),
            })
        }
    }
}
