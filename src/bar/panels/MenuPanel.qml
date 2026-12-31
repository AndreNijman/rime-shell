import QtQuick
import Quickshell.Io
import "../"
import "../state"
import "../../"
import "../../components"
import "../../nexus"
import "../../services"
import "power.js" as Power

// The Rime menu: what runs here, the way to the settings, and power. What there
// is to choose and what each runs is PowerActions, as in the classic menu. What
// ends the session asks first, in the menu's own place.
BarPanel {
    id: root
    panelWidth: root.theme.px(300)
    property bool steady: false          // just turned into the question: a click beside it is a slip

    property string asking: ""           // the action in question
    property string asked: ""            // the last one, still readable while the question fades
    readonly property var words: Power.words(root.asked)

    onOpened: { root.asking = ""; up.reload() }
    onClosed: { root.asking = ""; ask.end() }
    onShownChanged: if (!root.shown) ask.end()
    Component.onCompleted: PowerActions.wanted = true

    Timer { id: slip; interval: 500; onTriggered: root.steady = false }

    function choose(action) {
        if (!Power.asks(action)) { Popups.closeAll(); PowerActions.runDirect(action); return }
        root.asked = action
        root.steady = true
        slip.restart()
        root.asking = action
        ask.begin()
    }
    function back() {
        const from = root.asking
        root.asking = ""
        ask.end()
        for (let i = 0; i < power.count; i++)
            if (power.itemAt(i).modelData === from) power.itemAt(i).focusIt()
    }
    Keys.onEscapePressed: function (event) {
        event.accepted = root.asking !== ""
        if (root.asking !== "") root.back()
    }

    function leave(then) { Popups.closeAll(); BarState.asked = root.screenName; then() }
    function keysOf(action) { return Power.keys(KeybindService.shortcutText(action)) }

    // The release and how long it has been up; either may be unknown.
    readonly property string release: UpdateStateService.bootedRelease !== "" ? UpdateStateService.bootedRelease : UpdateStateService.checker.running
    property string uptime: ""
    FileView {
        id: up
        path: "/proc/uptime"
        printErrors: false
        onLoaded: root.uptime = Power.upFor(parseFloat(text()))
    }

    Item {
        width: root.contentWidth
        height: root.asking !== "" ? question.height : list.height

        PanelPage {
            id: list
            width: parent.width
            panel: root; current: root.asking === ""; side: -1

            BarPart {
                width: list.width; height: root.theme.px(40)
                Rectangle {
                    id: chip
                    x: root.theme.px(8); y: root.theme.px(4)
                    width: root.theme.px(32); height: width; radius: root.theme.px(10)
                    color: Theme.surfaceHigh
                    RimeMark {
                        anchors.centerIn: parent
                        width: root.theme.px(20); height: Math.round(width * 36.194 / 44)
                        small: true
                        accent: Theme.textSecondary; foreground: Theme.textSecondary
                    }
                }
                Column {
                    anchors { left: chip.right; leftMargin: root.theme.px(11); right: parent.right; verticalCenter: chip.verticalCenter }
                    BarText { width: parent.width; k: root.k; text: "Rime"; font.weight: Font.DemiBold; color: Theme.textPrimary }
                    BarText {
                        objectName: "menuAbout"
                        width: parent.width; k: root.k
                        visible: text !== ""
                        text: [root.release, root.uptime].filter(s => s !== "").join(", ")
                        font.pixelSize: root.theme.fs(12); font.weight: Font.Normal
                        color: Theme.textSecondary; elide: Text.ElideRight
                    }
                }
            }
            PanelList {
                width: list.width
                most: root.maxHeight - root.pad.top - root.pad.bottom - root.theme.px(50)
                spacing: root.theme.px(2)
                PanelItem {
                    width: list.width; icon: "sliders"; label: "Settings"; keys: root.keysOf("dashboard-config")
                    onActivated: root.leave(() => NexusState.openAt("", root.screenName))
                }
                PanelItem {
                    width: list.width; icon: "image"; label: "Wallpaper"; keys: root.keysOf("wallpaper-toggle")
                    onActivated: root.leave(() => Popups.wallpaperOpen = true)
                }
                PanelItem {
                    width: list.width; icon: "keyboard"; label: "Shortcuts"; keys: root.keysOf("cheatsheet-toggle")
                    onActivated: root.leave(() => { Popups.cheatSheetScreen = root.screenName; Popups.cheatSheetOpen = true })
                }
                BarPart {
                    width: list.width; height: root.theme.px(17)
                    Rectangle {
                        anchors { left: parent.left; right: parent.right; margins: root.theme.px(6); verticalCenter: parent.verticalCenter }
                        height: 1; color: Theme.surfaceSelected
                    }
                }
                Repeater {
                    id: power
                    // Windows and Gaming Mode only where they work.
                    model: Power.ORDER.filter(a => PowerActions.visibleActions.some(v => v.action === a))
                    PanelItem {
                        required property string modelData
                        width: list.width
                        icon: Power.words(modelData).icon; label: Power.words(modelData).name
                        keys: modelData === "lock" ? root.keysOf("session-lock") : ""
                        onActivated: root.choose(modelData)
                    }
                }
            }
        }
        PanelPage {
            id: question
            width: parent.width
            panel: root; current: root.asking !== ""; side: 1
            PanelAsk {
                id: ask
                width: question.width
                title: root.words.ask; text: root.words.text; yes: root.words.yes; bad: root.words.bad
                onCancelled: root.back()
                onConfirmed: {
                    const action = root.asking
                    if (action === "") return
                    Popups.closeAll()
                    PowerActions.run(action)
                }
            }
        }
    }
}
