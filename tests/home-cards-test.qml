import QtQuick
import Quickshell
import Quickshell.Io
import "../src/services/home"

// ─────────────────────────────────────────────────────────────────────────────
// home-cards-test.qml — the Dashboard Home's calendar card, in a real window.
//
// Driven by tests/run-home-cards-test.sh on a headless compositor. The card is
// the shipped file; the test window stands in for the Dashboard, and hiding it
// is what closing the Dashboard does to the card's window.
//
//   calendar  "today" follows the date while the card is on screen (its own
//             re-sync timer fires across midnight), the timer stops while the
//             window is hidden, and the day is re-read the moment the window
//             is shown again on a later day. The date comes from the card's
//             nowOverride; the timer is the card's own, shortened in place.
//             A month the user navigated to is kept while the day is unchanged.
//   profile   uptime comes from /proc/uptime, never from a process: the text
//             matches what `uptime -p | sed …` printed for every value in
//             tests/fixtures/uptime-p-procps-4.0.6.txt, and the live card matches
//             that pipeline run beside it when the host has the same procps. It
//             is re-read the moment the card is shown and not at all while its
//             window is hidden.
//   page      both cards also stop when their page is hidden inside a window
//             that stays open, as when the Dashboard switches away from Home:
//             an Item's `visible` reads false under a hidden parent. The runner counts every `uptime` the card runs.
// ─────────────────────────────────────────────────────────────────────────────

ShellRoot {
    id: root

    property int passed: 0
    property int failed: 0

    function check(name, cond, detail) {
        if (cond) { root.passed++; console.log("  PASS  " + name) }
        else      { root.failed++; console.log("  FAIL  " + name + (detail !== undefined ? " (" + detail + ")" : "")) }
    }

    // The card's own timer of that period. StatCard's default property puts a
    // card's declarations inside its inner item, so the search walks down.
    function cardTimer(it, ms) {
        if (!it) return null
        const r = it.resources
        for (let i = 0; r && i < r.length; i++)
            if (r[i] && r[i].interval === ms && r[i].repeat === true && r[i].triggeredOnStart !== undefined) return r[i]
        for (let j = 0; j < it.children.length; j++) {
            const t = cardTimer(it.children[j], ms)
            if (t) return t
        }
        return null
    }

    // The day cells that draw the "today" highlight.
    function todayCells(it, out) {
        if (!it) return out
        if (it.isToday === true) out.push(it.modelData.n)
        for (let i = 0; i < it.children.length; i++) todayCells(it.children[i], out)
        return out
    }

    FloatingWindow {
        id: win
        implicitWidth: 320
        implicitHeight: 320
        visible: true
        color: "#101010"

        // The Dashboard's page: hidden when another page is chosen while the
        // window stays open (LazyPage sets its own `visible`).
        Item {
            id: calPage
            anchors.fill: parent
            CalendarCard {
                id: cal
                anchors.fill: parent
                nowOverride: new Date(2026, 11, 14, 23, 59, 40).getTime()
            }
        }
    }

    FloatingWindow {
        id: profWin
        implicitWidth: 360
        implicitHeight: 120
        visible: true
        color: "#101010"

        Item {
            id: profPage
            anchors.fill: parent
            ProfileCard {
                id: prof
                anchors.fill: parent
            }
        }
    }

    // procps 4.0.6's `uptime -p`, after the card's old seds, for fixed uptimes.
    FileView {
        id: table
        path: Quickshell.env("HOME_CARDS_UPTIME_TABLE") || ""
        blockLoading: true
    }

    // The card's old pipeline, run here as the reference. UPTIME_BIN is the
    // real binary by absolute path: the runner counts every `uptime` reached
    // through PATH, which is how the card would run one.
    property string pipeOut: ""
    property string pipeVersion: ""
    property bool pipeDone: false
    Process {
        id: pipe
        command: ["sh", "-c",
            "\"$UPTIME_BIN\" -V | sed 's/.* //'; " +
            "\"$UPTIME_BIN\" -p | sed 's/up //' | sed 's/ hours\\?/h/' | " +
            "sed 's/ minutes\\?/m/' | sed 's/ days\\?/d/' | sed 's/, / /g'"]
        stdout: StdioCollector {
            onStreamFinished: {
                const l = text.trim().split("\n")
                root.pipeVersion = l[0] || ""
                root.pipeOut = l[1] || ""
                root.pipeDone = true
            }
        }
    }

    property int step: 0
    property int ticks: 0
    property var calTimer: null
    property var profTimer: null
    property int waited: 0
    property int tries: 0

    Timer {
        interval: 100; repeat: true; running: true
        onTriggered: {
            root.ticks++
            if (root.ticks > 300) { root.check("the test finished in time", false, "stuck at step " + root.step); root.finish(); return }
            switch (root.step) {
            case 0:
                if (!win.visible || cal.width <= 0) break
                root.check("the card reads the injected date: today is the 14th of December 2026",
                           cal._today === 14 && cal._todayMonth === 11 && cal._todayYear === 2026,
                           cal._today + "/" + (cal._todayMonth + 1) + "/" + cal._todayYear)
                root.check("the card counts as on screen while its window is shown", cal._live === true, "_live=" + cal._live)
                root.calTimer = root.cardTimer(cal, 30000)
                root.check("the card has its 30 s re-sync timer", root.calTimer !== null)
                if (!root.calTimer) { root.finish(); return }
                root.check("the re-sync timer runs while the card is on screen", root.calTimer.running === true)
                root.calTimer.interval = 200
                cal.nowOverride = new Date(2026, 11, 15, 0, 0, 20).getTime()
                root.waited = 0
                root.step = 1
                break
            case 1:     // midnight passes with the card open: the timer must pick it up
                if (cal._today !== 15 && ++root.waited < 20) break
                root.check("across midnight with the card open, its timer moves today to the 15th",
                           cal._today === 15, "today=" + cal._today)
                const cells = root.todayCells(cal, [])
                root.check("exactly one cell is highlighted, and it is the 15th",
                           cells.length === 1 && cells[0] === 15, JSON.stringify(cells))
                win.visible = false
                root.step = 2
                break
            case 2:     // the Dashboard closes
                root.check("a hidden window takes the card off screen", cal._live === false, "_live=" + cal._live)
                root.check("and stops its re-sync timer", root.calTimer.running === false)
                cal.nowOverride = new Date(2027, 0, 2, 9, 0, 0).getTime()
                root.waited = 0
                root.step = 3
                break
            case 3:
                if (++root.waited < 6) break    // 600 ms: three timer periods, had it kept running
                root.check("nothing re-reads the date while the card is hidden", cal._today === 15, "today=" + cal._today)
                win.visible = true
                root.waited = 0
                root.step = 4
                break
            case 4:     // reopened on a later day (and a later month and year)
                if (!cal._live && ++root.waited < 20) break
                root.check("reopened on a later day, the card shows the 2nd of January 2027 at once",
                           cal._today === 2 && cal._todayMonth === 0 && cal._todayYear === 2027
                           && cal._month === 0 && cal._year === 2027,
                           cal._today + "/" + (cal._todayMonth + 1) + "/" + cal._todayYear + " showing " + (cal._month + 1) + "/" + cal._year)
                const c2 = root.todayCells(cal, [])
                root.check("and highlights the 2nd", c2.length === 1 && c2[0] === 2, JSON.stringify(c2))
                cal._next()         // the user looks at next month
                win.visible = false
                root.step = 5
                break
            case 5:
                win.visible = true
                root.waited = 0
                root.step = 6
                break
            case 6:
                if (!cal._live && ++root.waited < 20) break
                root.check("reopened on the same day, the month the user navigated to is kept",
                           cal._month === 1 && cal._year === 2027, (cal._month + 1) + "/" + cal._year)
                calPage.visible = false     // another Dashboard page; the window stays open
                root.step = 7
                break
            case 7:
                root.check("on another page of an open window the card is off screen and its timer stops",
                           cal._live === false && root.calTimer.running === false,
                           "_live=" + cal._live + " timer running=" + root.calTimer.running)
                calPage.visible = true
                root.step = 8
                break
            case 8:
                root.check("and back on its page it is on screen again", cal._live === true, "_live=" + cal._live)
                root.step = 10
                break

            // ── profile ──────────────────────────────────────────────────────
            case 10: {
                const lines = String(table.text()).split("\n").filter(l => l !== "" && l.charAt(0) !== "#")
                let bad = []
                for (const l of lines) {
                    const i = l.indexOf("|")
                    const got = prof._prettyUptime(parseFloat(l.slice(0, i)))
                    if (got !== l.slice(i + 1)) bad.push(l.slice(0, i) + " s: \"" + got + "\" not \"" + l.slice(i + 1) + "\"")
                }
                root.check("uptime reads as `uptime -p | sed …` printed for all " + lines.length + " fixture values",
                           lines.length >= 20 && bad.length === 0, lines.length + " values; " + bad.slice(0, 3).join("; "))
                root.check("the card has read an uptime without starting a process", prof._uptime !== "", "\"" + prof._uptime + "\"")
                root.check("and counts as on screen while its window is shown", prof._live === true, "_live=" + prof._live)
                root.profTimer = root.cardTimer(prof, 60000)
                root.check("its 60 s refresh runs while it is on screen", root.profTimer !== null && root.profTimer.running === true)
                if (!root.profTimer) { root.finish(); return }
                root.profTimer.interval = 200
                root.step = 11
                break
            }
            case 11:    // the reference pipeline, then a fresh read by the card
                root.pipeDone = false
                pipe.running = true
                root.step = 12
                break
            case 12:
                if (!root.pipeDone) break
                profWin.visible = false
                root.step = 13
                break
            case 13:
                prof._uptime = "stale"
                root.waited = 0
                root.step = 14
                break
            case 14:    // hidden: three refresh periods pass with nothing read
                if (++root.waited < 6) break
                root.check("nothing reads uptime while the card is hidden",
                           prof._uptime === "stale" && root.profTimer.running === false,
                           "\"" + prof._uptime + "\", timer running=" + root.profTimer.running)
                // Back to the card's own minute, so only the read on show can
                // replace "stale" in the next 300 ms.
                root.profTimer.interval = 60000
                profWin.visible = true
                root.waited = 0
                root.step = 15
                break
            case 15: {  // shown: re-read at once, not on the next minute
                if (prof._uptime === "stale" && ++root.waited < 3) break
                if (root.tries === 0)
                    root.check("shown again, the card re-reads uptime at once", prof._uptime !== "stale", "\"" + prof._uptime + "\"")
                if (root.pipeVersion !== "4.0.6") {
                    console.log("  NOTE  the host's uptime is procps-ng " + root.pipeVersion
                                + ", not 4.0.6; the live comparison is the fixture's job here")
                } else if (prof._uptime !== root.pipeOut && ++root.tries < 3) {
                    root.step = 11      // a minute turned over between the two reads
                    break
                } else {
                    root.check("the live card says what the old pipeline says now: \"" + root.pipeOut + "\"",
                               prof._uptime === root.pipeOut, "card \"" + prof._uptime + "\"")
                }
                profPage.visible = false    // another Dashboard page; the window stays open
                root.step = 16
                break
            }
            case 16:
                root.check("on another page of an open window the profile card stops refreshing",
                           prof._live === false && root.profTimer.running === false,
                           "_live=" + prof._live + " timer running=" + root.profTimer.running)
                root.finish()
            }
        }
    }

    function finish() {
        root.step = 99
        console.log("passed=" + root.passed + " failed=" + root.failed)
        Qt.exit(root.failed === 0 ? 0 : 1)
    }
}
