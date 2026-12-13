import Quickshell
import Quickshell.Io
import QtQuick
import "./src/services"
import "./src/state"

// The host for tests/run-idle-dim-test.sh, which stages it at the repo root as
// .idle-dim-test.qml. It loads the shipped IpcManager (so `qs ipc call idle ...`
// reaches the real `idle` target, not a copy staged for the test) and the
// shipped IdleDimService, and reports what the runner cannot see from outside:
//   * when BrightnessService has finished its start-up lookup ("ready");
//   * every changedExternally, the signal that raises the brightness OSD. The
//     Shell's own dim and restore must raise none.
//   * BrightnessService's own idea of the level (`qs ipc call idle-dim-test raw`),
//     which must follow the panel again after a refused write.
// The runner drives everything else (hypridle, input, the fake backlight).
ShellRoot {
    id: t

    property var _ipc: IpcManager
    property var _idleDim: IdleDimService

    IpcHandler {
        target: "idle-dim-test"
        function raw(): int { return BrightnessService.raw }
    }

    Connections {
        target: BrightnessService
        function onChangedExternally(value) {
            console.warn("idle-dim-test: osd brightness " + value)
        }
        function onDiscoveredChanged() { t._report() }
    }

    function _report() {
        if (!BrightnessService.discovered) return
        console.warn("idle-dim-test: ready pid=" + Quickshell.processId
                     + " device=" + BrightnessService.device
                     + " max=" + BrightnessService.max
                     + " raw=" + BrightnessService.raw)
    }

    Component.onCompleted: t._report()
}
