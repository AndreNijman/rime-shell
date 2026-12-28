import QtQuick
import Quickshell.Io
import Quickshell.Services.Pipewire
import "../"
import "../../"
import "../../apps/kit"
import "../../components"
import "../../services"
import "pages.js" as Pages
import "system.js" as Sys

Column {
    id: root
    readonly property ThemeSet theme: Phone.theme
    width: parent ? parent.width : 0
    readonly property var mic: Pipewire.defaultAudioSource
    readonly property bool micReady: root.mic !== null && root.mic.ready && root.mic.audio !== null
    PwObjectTracker { objects: root.mic ? [root.mic] : [] }
    ServiceRef { service: PermissionsService; active: true }

    SetGroup {
        title: "Screen lock"
        SetRow {
            label: "Change PIN or password"; arrow: !root.changing
            detail: root.done ? "Changed" : "Also used for admin changes"
            onTapped: { if (root.changing) root.stop(); else root.changing = true; root.done = false }
        }
        Column {
            visible: root.changing
            width: parent.width; spacing: root.theme.px(8); topPadding: root.theme.px(4); bottomPadding: root.theme.px(14)
            // Filled, three rows of dots: each keeps its name over it.
            component Named: Line { size: PhoneLook.text.small; quiet: true; weight: 600; topPadding: root.theme.px(4) }
            Named { text: "Current" }
            SetField { id: current; width: parent.width; secret: true; placeholder: "Current PIN or password"; onAccepted: wanted.take() }
            SetNote { wrong: true; text: root.atCurrent ? root.problem : "" }
            Named { text: "New" }
            SetField { id: wanted; width: parent.width; secret: true; placeholder: "New one, 6 or more"; onAccepted: again.take() }
            Named { text: "New again" }
            SetField { id: again; width: parent.width; secret: true; placeholder: "New one again"; onAccepted: root.change() }
            SetNote { wrong: true; text: root.atCurrent ? "" : root.problem }
            Row {
                width: parent.width; spacing: root.theme.px(8); topPadding: root.theme.px(8)
                PillButton { width: (parent.width - parent.spacing) / 2; label: "Cancel"; onTapped: root.stop() }
                PillButton { width: (parent.width - parent.spacing) / 2; strong: true; label: passwd.running ? "Changing" : "Change"; enabled: !passwd.running; onTapped: root.change() }
            }
        }
        SetRow {
            label: "Lock after"; end: Pages.seconds(SettingsService.screenTimeout); arrow: true
            onTapped: PhoneSettings.page = "display"
        }
        SetRow { label: "Lock now"; acts: true; onTapped: LockState.lock() }
    }
    SetGroup {
        title: "Notifications while locked"
        SetChoice {
            name: "Notifications while locked"
            detail: SettingsService.lockNotifications === "all" ? "Anyone who picks up the phone can read them"
                  : SettingsService.lockNotifications === "none" ? "Nothing until it is unlocked" : "Only which app, and how many"
            value: SettingsService.lockNotifications
            options: [{ value: "all", label: "Everything" }, { value: "hidden", label: "App only" }, { value: "none", label: "None" }]
            onChosen: v => SettingsService.set("lockNotifications", v)
        }
    }

    // passwd is told on its own input, never on a command line, which any
    // program could read.
    property bool changing: false
    property bool done: false
    property string problem: ""
    readonly property bool atCurrent: /current PIN/.test(root.problem)
    function stop() { current.text = ""; wanted.text = ""; again.text = ""; root.changing = false; root.problem = ""; PhoneSettings.view?.settle() }
    function change() {
        if (passwd.running) return
        root.problem = Pages.pinProblem(current.text, wanted.text, again.text)
        if (root.problem !== "") return
        passwd.said = ""
        passwd.running = true
    }
    Process {
        id: passwd
        property string said: ""
        property int code: 0
        property int left: 0
        command: ["sh", "-c", "command -v passwd >/dev/null 2>&1 || exit 127; exec passwd 2>&1"]
        environment: ({ LC_ALL: "C" })
        stdinEnabled: true
        stdout: StdioCollector { onStreamFinished: { passwd.said = this.text; passwd.part() } }
        onStarted: { left = 2; write(current.text + "\n" + wanted.text + "\n" + again.text + "\n") }
        onExited: c => { code = c; part() }
        function part() {
            left -= 1
            if (left > 0) return
            const p = Sys.passwdProblem(code, said)
            if (p !== "") { root.problem = p; return }
            root.stop()
            root.done = true
        }
    }

    SetGroup {
        title: "Privacy"
        SetSwitch {
            visible: root.micReady
            label: "Microphone"; detail: on ? "Apps can listen when you use them" : "Muted for every app"
            on: root.micReady && !root.mic.audio.muted
            onToggled: root.mic.audio.muted = on
        }
        SetRow { visible: !root.micReady; tappable: false; label: "Microphone"; fault: true; detail: "Rime found no microphone in this phone" }
    }

    SetGroup {
        title: "App access"
        SetNote {
            text: !PermissionsService.checked ? "Reading what each app may use"
                : !PermissionsService.available ? "Rime couldn't check what apps can use."
                : PermissionsService.apps.length === 0 ? "No app has asked for anything." : ""
        }
        PillButton {
            visible: PermissionsService.checked && !PermissionsService.available
            plain: true; label: "Try again"; onTapped: PermissionsService.refresh()
        }
        SetNote { wrong: true; text: PermissionsService.lastError }
        Repeater {
            // A count: a new list every sweep must not rebuild the rows.
            model: PermissionsService.available ? PermissionsService.apps.length : 0
            Column {
                id: app
                required property int index
                readonly property var it: PermissionsService.apps[index] ?? null
                readonly property var said: app.it ? Sys.access(app.it, MobileApps.byId(app.it.id)?.name ?? "") : { name: "", detail: "" }
                property bool more: false
                width: parent.width
                SetRow {
                    lined: app.index > 0
                    label: app.said.name; detail: app.said.detail
                    onTapped: app.more = !app.more
                }
                Repeater {
                    model: app.more && app.it ? app.it.rows.length : 0
                    Column {
                        id: one
                        required property int index
                        readonly property var row: app.it ? app.it.rows[index] ?? null : null
                        readonly property var controls: one.row ? PermissionsService.controlsFor(one.row) : []
                        width: parent.width
                        SetRow {
                            tappable: false
                            label: one.row ? one.row.label : ""
                            detail: !one.row ? "" : one.row.headline + ", enforced by " + one.row.enforcerLabel
                                    + (one.controls.length > 0 ? ". " + one.row.timingLabel : one.row.enforcerWhy !== "" ? ". " + one.row.enforcerWhy : "")
                        }
                        Flow {
                            visible: one.controls.length > 0
                            width: parent.width; spacing: root.theme.px(8); bottomPadding: root.theme.px(8)
                            Repeater {
                                model: one.controls
                                PillButton {
                                    required property var modelData
                                    label: modelData.label; enabled: !PermissionsService.busy
                                    onTapped: PermissionsService.revoke(one.row, modelData.verb)
                                }
                            }
                        }
                    }
                }
            }
        }
    }
}
