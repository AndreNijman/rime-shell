import QtQuick
import Quickshell
import Quickshell.Io
import "../"
import "../../"
import "../../apps/kit"
import "../../services"
import "../../services/liveupdate.js" as L
import "system.js" as Sys

// Reads what the updater wrote, as Settings → Updates does on the desktop, and
// hands the update itself to `sudo rime update` in a terminal.
Column {
    id: root
    width: parent ? parent.width : 0
    readonly property var hero: L.hero(UpdateStateService.status, UpdateStateService.checker)
    property bool hasRime: false
    property bool asked: false
    property string kernel: ""
    property string release: ""

    SetGroup {
        SetRow {
            tappable: false
            label: root.hero.title; detail: root.hero.detail.replace("This computer", "This phone")
            detailInk: root.hero.tone === "bad" ? PhoneLook.appAccent : PhoneLook.pageSecond
        }
        PillButton {
            width: parent.width; strong: true
            visible: root.hasRime
            label: "Update in a terminal"
            onTapped: DesktopExec.runInTerminal(L.UPDATE_ARGV)
        }
        SetRow {
            visible: UpdateStateService.whatsNew !== null
            label: "What's in this update"; arrow: true
            onTapped: ReleaseService.openUrl(UpdateStateService.whatsNew.url)
        }
        SetNote { visible: root.asked && !root.hasRime; text: "The rime command is not on this system, so it can't update itself yet." }
        SetNote { visible: root.hasRime; text: "It asks for your PIN or password. Keep the phone on a charger." }
    }
    SetGroup {
        title: "This phone"
        SetRow { tappable: false; label: "Rime"; end: UpdateStateService.bootedRelease || root.release || "Not known" }
        SetRow { tappable: false; label: "Kernel"; end: root.kernel || "Not known" }
    }

    Ask { id: askRime; onAnswered: code => { root.hasRime = code !== 127; root.asked = true } }
    Ask { id: askKernel; onAnswered: (code, out) => root.kernel = out.trim() }
    Component.onCompleted: { askRime.ask(["rime", "--version"]); askKernel.ask(["uname", "-rm"]) }
    FileView {
        path: "/etc/os-release"; printErrors: false
        onLoaded: { const m = text().match(/^PRETTY_NAME="?([^"\n]*)/m); root.release = m ? m[1] : "" }
    }
}
