import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Services.Pipewire
import "../"
import "../../"
import "../../apps/kit"
import "system.js" as Sys

// Every part of the phone: whether the system has a driver for it, a way to
// try it where there is one, and the person's own word on whether it works.
Column {
    id: root
    readonly property ThemeSet theme: Phone.theme
    width: parent ? parent.width : 0
    readonly property var parts: HardwareState.parts
    property string open: ""
    readonly property var mic: Pipewire.defaultAudioSource
    Component.onCompleted: HardwareState.look()
    Component.onDestruction: HardwareState.test = ""

    SetGroup {
        SetNote {
            wrong: HardwareState.failed
            text: HardwareState.failed ? "The check itself did not run"
                : root.parts === null ? "Looking" : Sys.summary(root.parts)
        }
        SetNote { text: "\"Found\" means Rime has a driver for it. Only trying it shows that it works." }
        SetRow { label: "Look again"; onTapped: HardwareState.look() }
    }
    SetGroup {
        Repeater {
            model: root.parts ? root.parts.length : 0
            Column {
                id: one
                required property int index
                readonly property var part: root.parts ? root.parts[one.index] ?? null : null
                readonly property bool more: one.part !== null && root.open === one.part.id
                width: parent.width
                SetRow {
                    lined: one.index > 0
                    label: one.part ? one.part.label : ""
                    detail: one.part && one.part.state !== "missing" ? one.part.detail + (one.part.said !== "" ? ". " + one.part.said : "") : ""
                    onTapped: root.open = one.more ? "" : one.part.id
                    Line {
                        readonly property string tone: one.part ? one.part.tone : ""
                        text: ({ good: "Works", bad: "Broken", found: "Found", off: "No driver", unknown: "Not known" })[tone] ?? ""
                        size: 15; quiet: true
                        color: tone === "bad" ? PhoneLook.pageInk : PhoneLook.pageSecond
                    }
                }
                Column {
                    visible: one.more
                    width: parent.width; spacing: root.theme.px(8); topPadding: root.theme.px(4); bottomPadding: root.theme.px(14)
                    // The microphone's own bar: it moves when it hears.
                    Rectangle {
                        visible: one.more && one.part.test === "mic"
                        width: parent.width; height: root.theme.px(14); radius: height / 2; color: PhoneLook.pageHigh
                        Rectangle { height: parent.height; radius: parent.radius; color: PhoneLook.pageButton; width: Math.max(height, parent.width * Math.min(1, ear.peak)) }
                        PwNodePeakMonitor { id: ear; node: root.mic; enabled: parent.visible && root.mic !== null }
                    }
                    Flow {
                        width: parent.width; spacing: root.theme.px(8)
                        PillButton {
                            visible: one.part !== null && ["touch", "colour", "speaker"].indexOf(one.part.test) >= 0
                            label: one.part && one.part.test === "speaker" ? (tone.running ? "Playing" : "Play a tone") : "Try it"
                            strong: true; small: true
                            onTapped: if (one.part.test === "speaker") tone.running = true; else HardwareState.test = one.part.test
                        }
                        PillButton { visible: one.part !== null && one.part.state !== "missing"; small: true; label: "Works"; onTapped: HardwareState.say(one.part.id, true) }
                        PillButton { visible: one.part !== null && one.part.state !== "missing"; small: true; label: "Doesn't"; onTapped: HardwareState.say(one.part.id, false) }
                        PillButton { visible: one.part !== null && one.part.said !== ""; small: true; label: "Clear"; plain: true; height: root.theme.px(44); onTapped: HardwareState.say(one.part.id, null) }
                    }
                    SetNote { wrong: true; text: one.more && one.part.test === "speaker" ? root.toneProblem : "" }
                }
            }
        }
    }
    property string toneProblem: ""
    Process {
        id: tone
        command: ["python3", "-I", Quickshell.shellDir + "/src/scripts/rime-hwcheck.py", "--tone"]
        onStarted: root.toneProblem = ""
        onExited: code => { if (code !== 0) root.toneProblem = "The tone could not be played" }
    }
}
