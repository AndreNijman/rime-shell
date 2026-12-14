import QtQuick
import Quickshell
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

        CalendarCard {
            id: cal
            anchors.fill: parent
            nowOverride: new Date(2026, 11, 14, 23, 59, 40).getTime()
        }
    }

    property int step: 0
    property int ticks: 0
    property var calTimer: null
    property int waited: 0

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
