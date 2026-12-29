pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import "../"
import "../services"

// What the rest of the phone may ask of the shell: the power and volume keys
// (dots-extra/mobile/labwc/rc.xml), hypridle, logind and the boot test. Not
// state/IpcManager.qml, which opens desktop surfaces the phone does not have.
Singleton {
    id: root

    IpcHandler {
        target: "lockscreen"
        function lock(): void { LockState.lock() }
        // Kept as the desktop has it, and as harmless: only PAM unlocks.
        function unlock(): void { }
    }
    IpcHandler {
        target: "idle"
        function dim(): void { IdleDimService.dim() }
        function screenOff(): void { IdleDimService.screenOff() }
        function wake(): void { IdleDimService.wake() }
        function state(): string { return IdleDimService.idleState }
    }
    // $XDG_RUNTIME_DIR/rime-mobile/front: the app in front, for what pauses the
    // others. The compositor calls an app active behind home and the lock too.
    // The launcher makes the folder and the file. Blocking, so that two changes
    // in a row are written in their order.
    FileView {
        id: front
        path: Quickshell.env("XDG_RUNTIME_DIR") + "/rime-mobile/front"
        preload: false
        atomicWrites: true
        blockWrites: true
        printErrors: false
        readonly property string app: MobileState.using
        onAppChanged: front.setText(front.app)
    }
    IpcHandler {
        target: "mobile"
        function status(): string { return MobileState.status() }
        function home(): void { MobileState.goHome() }
        // As a tap on its icon, for a command that is to be seen: what is only
        // started opens behind home. By its desktop entry's id.
        function open(id: string): bool { return MobileState.openById(id) }
        // For an app that something else is about to start: its opening card, if
        // the person is still waiting for it or doing nothing else (rime-os,
        // nix/mobile/android/rest).
        function waitFor(id: string): bool { return MobileState.waitFor(id) }
        // With the camera in front they are its shutter.
        function volume(way: string): void {
            root.notTheKey()
            if (MobileState.view === "app" && MobileState.current?.appId === "org.rimeos.Camera" && !LockState.locked) Quickshell.execDetached(["rime-camera-app", "ipc", "call", "camera", "press"])
            else MobileVolume.step(way === "up" ? 0.05 : -0.05)
        }
        // For the app in front (PhoneTurn.qml): "landscape" or "portrait".
        function turn(way: string): bool { return PhoneTurn.turn(way) }
        function power(): void { root.powerKey() }
    }

    // The power key locks and turns the screen off, or only wakes it. It acts as
    // it comes up, and its press alone has woken the screen by then. So the first
    // time it comes up after the screen came on belongs to that press, however
    // long it was held, unless something else is known to have woken it.
    property real _wokeAt: 0
    property bool _pressWoke: false
    function notTheKey() { root._pressWoke = false }
    Connections {
        target: RingLight
        function onRingingChanged() { if (RingLight.ringing) root.notTheKey() }
    }
    Connections {
        target: IdleDimService
        function onScreenIsOffChanged() {
            if (IdleDimService.screenIsOff) root._pressWoke = true
            else { root._wokeAt = Date.now(); MobileState.fillAll(); Time.refresh() }      // before it is drawn: the lock is black until now
            // logind puts the phone to sleep once its session is idle, and this
            // is where every way of turning the screen off or on comes past.
            Quickshell.execDetached(["busctl", "--system", "call", "org.freedesktop.login1",
                                     "/org/freedesktop/login1/session/auto", "org.freedesktop.login1.Session",
                                     "SetIdleHint", "b", String(IdleDimService.screenIsOff)])
        }
    }
    function powerKey() {
        const woke = root._pressWoke
        root._pressWoke = false
        if (IdleDimService.screenIsOff) { IdleDimService.wake(); return }
        if (woke && Date.now() - root._wokeAt < 5000) return
        LockState.lock()
        IdleDimService.screenOff()
        _off.go(true)
    }
    Process {
        id: _off
        // One that is dark already, whatever the shell took it for, is lit by the
        // key: nobody presses it to turn off what is off.
        function go(byKey) {
            _off.command = ["bash", "-c", (byKey ? 'now=$(wlopm 2>/dev/null) && [ -n "$now" ] && ! grep -q " on$" <<<"$now" && exit 3; ' : "") + 'exec bash "$0" off',
                            Quickshell.shellDir + "/src/scripts/DpmsControl.sh"]
            _off.running = true
        }
        stderr: SplitParser { onRead: line => console.warn("rime-mobile: " + line) }
        // A screen that did not go off must not be taken for one that did. And
        // someone who came back meanwhile has it on, whichever was done last.
        onExited: code => { if (code !== 0) IdleDimService.wake(); else if (!IdleDimService.keepsDark) _on.running = true }
    }
    Process { id: _on; command: ["bash", Quickshell.shellDir + "/src/scripts/DpmsControl.sh", "on"] }

    Connections { target: Phone; function onSettledChanged() { if (Phone.settled) MobileState.fillAll() } }
    // The compositor makes the output anew when it had lost the seat (a sleep that
    // changes the console), and a new one is lit. Nobody asked for that.
    Connections {
        target: Quickshell
        function onScreensChanged() {
            Time.refresh()
            if (IdleDimService.keepsDark && Quickshell.screens.length > 0 && !_off.running) _off.go(false)
        }
    }
}
