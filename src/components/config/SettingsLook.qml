pragma Singleton
import QtQuick
import "../../"

// Which look Settings draws itself in, and that look's own colours and times.
// `on` follows the top bar: with one of the experimental bars Settings is the
// black window with the sidebar, with the classic bar it is what it was. Every
// shared control reads this, so a page is written once and both looks use it.
QtObject {
    id: look

    readonly property bool on: SettingsService.newBar

    // False while a page or the window comes in (SettingsHost): what the page
    // learns in that time is simply there, two movements at once read as a jump.
    property bool settled: true

    readonly property var whenItCounts: ({ relogin: "Counts from the next login.", reboot: "Counts from the next restart." })
    // What a program said, as a sentence: no code marks, a capital first.
    function says(text) {
        const s = String(text === undefined || text === null ? "" : text).trim()
        const t = s.replace(/`/g, "").replace(/\s+\u2014\s+/g, ", ")
        return s.charAt(0) === "`" ? t : t.charAt(0).toUpperCase() + t.slice(1)
    }
    // The new look's words or value, else today's.
    function pick(fresh, classic) { return look.on ? fresh : classic }

    // A grey between the surface and the text on it: 0 is the surface.
    function _step(k) {
        const a = Theme.background, b = Theme.text
        return Qt.rgba(a.r + (b.r - a.r) * k, a.g + (b.g - a.g) * k, a.b + (b.b - a.b) * k, 1)
    }

    readonly property color card:        Theme.surfaceRaised
    readonly property color chip:        Theme.surfaceHigh
    readonly property color field:       look._step(0.107)
    readonly property color line:        look._step(0.112)
    readonly property color button:      look._step(0.128)
    readonly property color marker:      look._step(0.136)
    readonly property color buttonHover: look._step(0.178)
    readonly property color track:       look._step(0.21)
    readonly property color thumb:       look._step(0.215)
    readonly property color low:         look._step(0.58)
    readonly property color dim:         Theme.subtext
    readonly property color accent:      Theme.active
    // Contrast-safe text on the accent (handles both dark and light mode accents).
    readonly property color accentInk:    Theme.onAccent
    readonly property color accentHover: Theme.darkSurface ? Qt.lighter(Theme.active, 1.12) : Qt.darker(Theme.active, 1.12)

    // "ok", "warn", "bad", "blue", "dim", or "" for plain text.
    function tone(name) {
        switch (name) {
        case "ok":   return Theme.success
        case "warn": return Theme.warning
        case "bad":  return Theme.danger
        case "blue": return Theme.active
        case "dim":  return look.dim
        }
        return Theme.textPrimary
    }
    function wash(name) {
        const c = look.tone(name)
        return name === "" || name === "dim" ? look.chip : Qt.rgba(c.r, c.g, c.b, 0.13)
    }

    // Movement. Everything follows the speed and Reduce motion.
    readonly property var glide:       [0.16, 1, 0.3, 1, 1, 1]
    readonly property var leave:       [0.42, 0, 1, 1, 1, 1]
    readonly property var arrive:      [0, 0, 0.58, 1, 1, 1]
    readonly property int pageMove:    Motion.spatial(400)
    readonly property int pageOut:     Motion.spatial(100)
    readonly property int pageFade:    Motion.effect(120)
    readonly property int pageWait:    Motion.effect(20)
    readonly property int pageFadeOut: Motion.effect(70)
    readonly property real travelPage: Motion.travel(18)
    readonly property int foldOpen:    Motion.spatial(340)
    readonly property int foldClose:   Motion.spatial(240)
    readonly property int travel:      Motion.spatial(340)
    readonly property int barIn:       Motion.spatial(380)
    readonly property int barOut:      Motion.spatial(200)
    // A row that was searched for lights up, holds and goes out again.
    readonly property int glowIn:      Motion.effect(285)
    readonly property int glowHold:    760
    readonly property int glowOut:     Motion.effect(855)
    readonly property int second:      1000    // the time that is left, once a second
    readonly property int markerMove:  Motion.spatial(260)
    // The window opens as a solid body whose contents come a moment later, and
    // closes the other way round: what is behind it never shows through text.
    readonly property int openMove:    Motion.spatial(420)
    readonly property int openBody:    Motion.effect(40)
    readonly property int openWait:    Motion.effect(50)
    readonly property int openInside:  Motion.effect(200)
    readonly property int closeMove:   Motion.spatial(170)
    readonly property int closeInside: Motion.effect(90)
    readonly property int closeWait:   Motion.effect(80)
    readonly property int closeBody:   Motion.effect(70)
}
