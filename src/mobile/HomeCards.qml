pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Services.Mpris
import Quickshell.Services.UPower
import "../"
import "../services"
import "../services/players.js" as Players
import "../apps/clock/clock.js" as Words

// What the stack on home has to say, what matters most first: a question that
// waits, a timer that runs, what is playing, the next alarm, the battery. Only
// facts, and only those there are. Nothing on them counts by the second: a timer
// says when it is over.
//   { key, small, title, digits, sign, run() }
Singleton {
    id: root
    readonly property var player: {
        const all = Mpris.players.values.filter(p => !/playerctld|kdeconnect|gsconnect/i.test(p.identity + p.dbusName))
        return all.find(p => p.playbackState === MprisPlaybackState.Playing) ?? Players.preferLocal(all)
    }
    readonly property bool playing: root.player !== null && root.player.playbackState === MprisPlaybackState.Playing
    // "81%, about 9 h left", as Controls says it too.
    readonly property string batteryLeft: {
        const b = UPower.displayDevice
        if (!PhoneBattery.present) return ""
        const s = PhoneBattery.plugged ? b.timeToFull : b.timeToEmpty, m = Math.round(s / 60)
        return m <= 0 || m > 48 * 60 ? "" : "about " + (m < 60 ? m + " min" : Math.round(m / 60) + " h") + (PhoneBattery.plugged ? " to full" : " left")
    }

    function _clock(ms) { const d = new Date(ms); return Words.time(d.getHours(), d.getMinutes(), Time.use24h) }
    function _day(ms) {
        const days = Math.round((new Date(ms).setHours(0, 0, 0, 0) - new Date(Time.date).setHours(0, 0, 0, 0)) / 86400000)
        return days <= 0 ? "Today" : days === 1 ? "Tomorrow" : Qt.formatDate(new Date(ms), "dddd")
    }
    function _openClock() { MobileState.openById("org.rimeos.Clock") }

    readonly property var cards: {
        const out = []
        const asks = NotificationService.list.find(n => MobileNotes.asks(n))
        if (asks) out.push({ key: "asks", small: MobileNotes.nameFor(asks), title: asks.summary, digits: "", sign: "go", run: () => MobileNotes.show(asks) })
        const timer = ClockService.timers.filter(t => t.next || t.left).sort((a, b) => (a.next || Infinity) - (b.next || Infinity))[0]
        if (timer) out.push(timer.next
            ? { key: "timer", small: "Timer, " + Words.length(timer.length), title: timer.label ? timer.label + " done at" : "Done at", digits: root._clock(timer.next), sign: "", run: root._openClock }
            : { key: "timer", small: "Timer, " + Words.length(timer.length), title: timer.label ? timer.label + " paused" : "Paused", digits: Words.count(timer.left), sign: "", run: root._openClock })
        if (root.player && root.player.trackTitle !== "")
            out.push({ key: "music", small: root.player.trackArtist || root.player.identity, title: root.player.trackTitle, digits: "",
                       sign: root.playing ? "pause" : "play", run: () => root.player.togglePlaying() })
        const alarm = ClockService.alarms.filter(a => a.next).sort((a, b) => a.next - b.next)[0]
        if (alarm) out.push({ key: "alarm", small: root._day(alarm.next), title: alarm.label || "Alarm", digits: root._clock(alarm.next), sign: "", run: root._openClock })
        if (PhoneBattery.present)
            out.push({ key: "battery", small: root.batteryLeft === "" ? "" : root.batteryLeft.charAt(0).toUpperCase() + root.batteryLeft.slice(1),
                       title: PhoneBattery.full ? "Battery full" : PhoneBattery.charging ? "Battery charging" : "Battery", digits: String(PhoneBattery.percent), sign: "",
                       run: () => MobileState.settingsAsked("battery") })
        return out
    }
}
