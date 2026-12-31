pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Services.Mpris
import "../../"
import "../../services"
import "../../services/players.js" as Players

// What is going on, for the plates beside the clock: music on the left; of the
// rest the most important on the right and a dot for each of the others. All
// of it is told by its service, nothing is polled.
Singleton {
    id: root

    readonly property var  player: Players.preferLocal(Players.music(Mpris.players.values))
    readonly property bool playing: root.player !== null && root.player.playbackState === MprisPlaybackState.Playing
    readonly property bool music: root.player !== null

    readonly property bool updating: UpdateStateService.status.ok === true
                                     && ["staged", "activating", "verifying"].includes(UpdateStateService.status.state)
    readonly property bool timerUrgent: ClockState.timerRunning && ClockState.timerLeft <= 30 && ClockState.timerLeft > 0

    // The most important first.
    readonly property var doing: {
        const out = []
        if (ScreenRecService.recording) out.push("record")
        if (root.updating) out.push("update")
        if (ClockState.timerStarted) out.push("timer")
        if (ClockState.swStarted) out.push("stopwatch")
        if (PushToTalkService.indicatorLabel !== "") out.push("voice")
        if (TouchpadService.live) out.push("touchpad")
        return out
    }
    // An open microphone, a phone that has begun to move this pointer and a
    // timer's last seconds are never left behind a dot.
    readonly property string first: PushToTalkService.micOpen ? "voice"
        : root.timerUrgent ? "timer"
        : root.doing.length > 0 ? root.doing[0] : ""
    readonly property int others: Math.max(0, root.doing.length - 1)
}
