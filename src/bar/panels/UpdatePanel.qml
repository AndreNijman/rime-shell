import QtQuick
import "../"
import "../../"
import "../../nexus"
import "../../services"
import "../../services/liveupdate.js" as Live
import "power.js" as Power

// An update that asks for you: what it is, the one thing to do about it, what is
// in it, and the page with the rest. Read from UpdateStateService, as the icon is.
BarPanel {
    id: root
    panelWidth: root.theme.px(360)
    readonly property var view: UpdateStateService.indicator
    readonly property var notes: UpdateStateService.whatsNew
    readonly property var state_: Live.hero(UpdateStateService.status, UpdateStateService.checker, UpdateRunService.run)
    // What finishes it: a restart, or logging out where that is enough.
    readonly property string ends: UpdateStateService.status.remaining === "session-restart" ? "logout" : "reboot"
    readonly property var words: Power.words(root.ends)
    property bool asking: false

    onOpened: root.asking = false
    onClosed: { root.asking = false; root.steady = false; ask.end() }
    onShownChanged: if (!root.shown) ask.end()
    Timer { id: slip; interval: 500; onTriggered: root.steady = false }
    function back() { root.asking = false; ask.end(); finish.forceActiveFocus(Qt.TabFocusReason) }
    Keys.onEscapePressed: function (event) {
        event.accepted = root.asking
        if (root.asking) root.back()
    }

    Item {
        width: root.contentWidth
        height: root.asking ? question.height : what.height
        PanelPage {
            id: what
            width: parent.width
            panel: root; current: !root.asking; side: -1
            PanelHead { width: what.width; text: "Rime update" }
            BarCard {
                width: what.width; gap: root.theme.px(4)
                BarText {
                    objectName: "updateTitle"
                    width: parent.width; k: root.k; wrapMode: Text.WordWrap
                    font.weight: Font.Bold; color: Theme.textPrimary
                    text: root.view.kind === "available" && root.notes && root.notes.release !== "" ? root.notes.release + " is ready"
                        : root.view.kind === "restart" && root.notes && root.notes.release !== "" ? root.notes.release + " is installed"
                        : root.view.kind !== "" ? root.view.tooltip : root.state_.title
                }
                BarText {
                    width: parent.width; k: root.k; wrapMode: Text.WordWrap; textFormat: Text.PlainText
                    visible: text !== ""
                    font.pixelSize: root.theme.fs(12); font.weight: Font.Normal; color: Theme.textSecondary
                    text: root.view.kind === "available" ? (root.notes && root.notes.from !== "" ? "You have " + root.notes.from + "." : "A newer Rime release.")
                        : root.view.kind === "restart" ? root.view.tooltip + "."
                        : root.state_.detail
                }
            }
            BarPart {
                width: what.width; height: root.theme.px(38)
                // (one that could not be installed can be tried again)
                visible: root.view.kind === "available" || root.view.kind === "failed" && UpdateRunService.run.phase === "failed"
                PanelButton {
                    objectName: "updateNow"
                    width: parent.width; implicitHeight: root.theme.px(38)
                    text: root.view.kind === "failed" ? "Try again" : "Update now"; label: text; tone: "go"
                    onActivated: { Popups.closeAll(); UpdateRunService.start(root.screenName) }
                }
            }
            BarPart {
                width: what.width; height: root.theme.px(38)
                visible: root.view.kind === "restart"
                PanelButton {
                    id: finish
                    objectName: "updateFinish"
                    width: parent.width; implicitHeight: root.theme.px(38)
                    text: root.words.name; tone: "go"
                    onActivated: { slip.restart(); root.steady = true; root.asking = true; ask.begin() }
                }
            }
            Column {
                width: what.width; spacing: root.theme.px(2)
                PanelItem {
                    width: parent.width
                    visible: root.notes !== null
                    label: "What's in this update"; keys: "rimeos.com"
                    onActivated: { const n = root.notes; Popups.closeAll(); if (n) ReleaseService.openUrl(n.url) }
                }
                PanelItem {
                    width: parent.width
                    label: "Update settings"
                    onActivated: { Popups.closeAll(); NexusState.openAt("updates", root.screenName) }
                }
            }
        }
        PanelPage {
            id: question
            width: parent.width
            panel: root; current: root.asking; side: 1
            PanelAsk {
                id: ask
                width: question.width
                title: root.words.ask; text: root.words.text; yes: root.words.yes; bad: root.words.bad
                onCancelled: root.back()
                onConfirmed: { if (!root.asking) return; Popups.closeAll(); PowerActions.run(root.ends) }
            }
        }
    }
}
