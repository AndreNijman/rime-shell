import QtQuick
import "../"
import "../../"
import "../../services"

// Setting up a recording of the screen, and while it runs, stopping it. Opened
// by the shortcut, the tile and the bar (BarState `_recording`); closing it
// calls the setup off.
BarPanel {
    id: root
    panelWidth: root.theme.px(420)
    // The recording must not begin with this panel in it, nor must the pointer
    // that picks a window or an area find it in the way: it starts when the
    // panel is gone.
    property bool starting: false
    onOpened: root.starting = false
    onClosed: if (root.starting) { root.starting = false; ScreenRecService.startRecording() }

    readonly property bool going: ScreenRecService.recording

    PanelHead {
        width: root.contentWidth; text: root.going ? "Recording" : "Record the screen"
        BarText { visible: root.going; anchors.verticalCenter: parent.verticalCenter; k: root.k; text: ScreenRecService.elapsedDisplay; font.weight: Font.DemiBold; color: Theme.textPrimary }
    }
    PanelTabs {
        visible: !root.going
        width: root.contentWidth
        options: [{ key: "screen", label: "Whole screen" }, { key: "window", label: "Window" }, { key: "region", label: "Area" }]
        current: ScreenRecService.captureTarget
        onPicked: key => { ScreenRecService.captureTarget = key; ScreenRecService.saveConfig() }
    }
    PanelOption {
        visible: !root.going
        width: root.contentWidth; label: "Computer sound"
        checked: ScreenRecService.audioSystem
        onToggled: v => { ScreenRecService.audioSystem = v; ScreenRecService.saveConfig() }
    }
    PanelOption {
        visible: !root.going
        width: root.contentWidth; label: "Microphone"
        checked: ScreenRecService.audioMic
        onToggled: v => { ScreenRecService.audioMic = v; ScreenRecService.saveConfig() }
    }
    PanelNote {
        visible: root.going
        width: root.contentWidth
        text: ({ screen: "The whole screen", window: "A window", region: "An area" })[ScreenRecService.captureTarget]
              + (ScreenRecService.audioSystem && ScreenRecService.audioMic ? ", with the computer's sound and the microphone"
               : ScreenRecService.audioSystem ? ", with the computer's sound" : ScreenRecService.audioMic ? ", with the microphone" : ", without sound")
    }
    BarPart {
        width: root.contentWidth; height: root.theme.px(38)
        PanelButton {
            objectName: "recordGo"
            anchors { left: parent.left; right: discard.visible ? discard.left : parent.right; rightMargin: discard.visible ? root.theme.px(8) : 0 }
            height: parent.height
            tone: root.going ? "" : "go"
            text: root.going ? "Stop recording" : "Start recording"
            onActivated: {
                if (root.going) ScreenRecService.stopRecording()
                else root.starting = true
                Popups.closeAll()
            }
        }
        PanelButton {
            id: discard
            objectName: "recordDiscard"
            visible: root.going
            anchors.right: parent.right
            height: parent.height
            text: "Throw away"; label: "Stop and throw the recording away"
            onActivated: { ScreenRecService.discardRecording(); Popups.closeAll() }
        }
    }
}
