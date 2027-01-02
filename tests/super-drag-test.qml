//@ pragma UseQApplication
import QtQuick
import Quickshell
import Quickshell.Io
import "src"
import "src/nexus"
import "src/windows"

// The notepad and Settings with nothing around them; run-super-drag-test.sh
// drags them and asks here where they are.
ShellRoot {
    id: root
    function at(r) { return r ? [r.x, r.y, r.w, r.h].join(" ") : "" }

    Nexus { id: settings; screen: Quickshell.screens[0]; screenName: Quickshell.screens[0].name }
    LazyLoader { id: pad; active: NotepadState.built; Notepad {} }

    IpcHandler {
        target: "test"
        function pad(): void { NotepadState.openAt(Quickshell.screens[0].name) }
        function padClose(): void { NotepadState.close() }
        function padAt(): string { return root.at(pad.item ? pad.item.placed : null) }
        function holding(): bool { return NotepadState.holding }
        function settings(): void { NexusState.openAt("appearance", "") }
        function settingsClose(): void { NexusState.close() }
        function settingsAt(): string { return root.at(settings.place) }
        function look(bar: string): void { SettingsService.set("barStyle", bar) }
    }
}
