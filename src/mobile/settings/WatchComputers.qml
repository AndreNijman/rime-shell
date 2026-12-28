import QtQuick
import Quickshell.Io
import "../"
import "../../"
import "../../components"
import "../../services"
import "../../apps/kit"

// Which of this person's computers get what the watch measures. None does until its switch is on (rime-remoted keeps
// it), and what is asked is `rime remote computers`, as on a desktop.
Column {
    id: root
    readonly property ThemeSet theme: Phone.theme
    readonly property var computers: ComputersService.computers.filter(c => c.trusted && c.health !== null)
    property bool adding: false
    property string wrong: ""
    ServiceRef { service: ComputersService; active: root.visible }

    Repeater {
        model: root.computers.map(c => c.id)
        SetSwitch {
            required property string modelData
            readonly property var computer: ComputersService.row(modelData)
            lined: true
            label: "Share readings with " + computer.name
            detail: ComputersService.noteFor === modelData && !ComputersService.noteOk ? ComputersService.note : "Steps, heart rate and sleep, for its Health app"
            enabled: ComputersService.busyFor === ""
            on: computer.health === true
            onToggled: ComputersService.setSwitch(modelData, "health", !on)
        }
    }
    SetRow {
        lined: true
        label: "See readings on a computer"; detail: "Pair one with this phone"
        onTapped: { root.adding = !root.adding; root.wrong = "" }
        LineSign { name: root.adding ? "up" : "down"; ink: PhoneLook.pageSecond; width: root.theme.px(20); height: width }
    }
    Column {
        visible: root.adding
        width: parent.width
        spacing: root.theme.px(8); bottomPadding: root.theme.px(10)
        SetNote { text: "On the computer, run this in a terminal. It shows an address and six digits:\nrime remote computers add --show-code" }
        SetField { id: address; width: parent.width; placeholder: "Address"; hints: Qt.ImhNoPredictiveText | Qt.ImhNoAutoUppercase | Qt.ImhUrlCharactersOnly; onAccepted: code.take() }
        SetField { id: code; width: parent.width; placeholder: "Six digits"; hints: Qt.ImhDigitsOnly; onAccepted: root.add() }
        SetNote { wrong: true; visible: root.wrong !== ""; text: root.wrong }
        PillButton {
            width: parent.width; strong: true
            enabled: !adds.running && address.text.trim() !== "" && /^\d{6}$/.test(code.text.trim())
            label: adds.running ? "Pairing" : "Pair the computer"
            onTapped: root.add()
        }
    }

    function add() {
        if (adds.running) return
        root.wrong = ""
        adds.command = ["rime", "remote", "computers", "add", "--", address.text.trim()]
        adds.running = true
    }
    // The digits go in on standard input, where no other program can read them.
    Process {
        id: adds
        stdinEnabled: true
        onStarted: { write(code.text.trim() + "\n"); stdinEnabled = false }
        stderr: StdioCollector { id: said }
        onExited: status => {
            stdinEnabled = true
            code.text = ""
            if (status === 0) { address.text = ""; root.adding = false; ComputersService.refresh() }
            else root.wrong = said.text.trim().split("\n").pop().replace(/^rime: /, "") || "The computer did not pair"
        }
    }
}
