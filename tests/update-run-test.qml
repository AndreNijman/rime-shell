import QtQuick
import Quickshell
import Quickshell.Io
import "./src"
import "./src/windows"
import "./src/bar/state"
import "./src/nexus"
import "./src/services"

// An update started from the shell: how it is asked for, and how the bar and
// Settings show it. Run by tests/run-update-run-test.sh.
ShellRoot {
    id: t
    property int passed: 0
    property int failed: 0
    function check(name, ok, got) {
        if (ok) t.passed++; else t.failed++
        console.warn((ok ? "  PASS  " : "  FAIL  ") + name + (ok || got === undefined ? "" : "  [" + got + "]"))
    }
    BarHost { id: host; screen: Quickshell.screens[0] }
    Nexus { id: nexus; screen: Quickshell.screens[0]; screenName: Quickshell.screens[0].name; topBar: host.bar }
    readonly property string here: Quickshell.screens[0].name

    function all(o, pred, out) {
        if (!o) return out
        if (pred(o)) out.push(o)
        for (const c of o.children || []) t.all(c, pred, out)
        return out
    }
    function named(n) { return t.all(host.bar.contentItem, o => o.objectName === n, [])[0] || null }
    function seen(o) { for (; o; o = o.parent) if (!o.visible) return false; return true }
    function shows(text) { return t.all(nexus.contentItem, o => typeof o.text === "string" && o.text.indexOf(text) >= 0 && t.seen(o), []).length > 0 }
    function button(label) { return t.all(nexus.contentItem, o => o.label === label && o.press !== undefined && o.variant !== undefined && t.seen(o), [])[0] || null }

    function put(path, text) { Quickshell.execDetached(["sh", "-c", "mkdir -p \"${1%/*}\"; printf '%s' \"$2\" > \"$1.tmp\" && mv -f \"$1.tmp\" \"$1\"", "sh", path, text]) }
    function answer(text) { t.put(Quickshell.env("UP_ANSWER"), text + "\n") }
    property double began: 0
    function progress(o) {
        const now = Math.floor(Date.now() / 1000)
        if (o.state === undefined && o.step === "checking") t.began = now
        t.put(Quickshell.env("RIME_UPDATE_PROGRESS"), JSON.stringify(Object.assign({ schema: 1, state: "running", step: "downloading", from: "2027.01.01",
            release: "2027.01.02", bytes: 0, total: 2815000000, rate: 14200000, message: "", started: t.began || now, updated: now }, o)))
    }
    property string ran: ""
    Process { id: cat; command: ["cat", Quickshell.env("UP_RECORD")]; stdout: StdioCollector { onStreamFinished: t.ran = this.text.trim() } }
    function shot(name) { const d = Quickshell.env("UP_SHOTS"); if (d) Quickshell.execDetached(["grim", d + "/" + name + ".png"]) }

    // Whether the plate's words ever faded while it was looked at.
    property bool looking: false
    property real low: 1
    FrameAnimation { running: t.looking; onTriggered: t.low = Math.min(t.low, t.named("barRightPlate").opacity) }

    property var steps: []
    property int at: 0
    Timer { id: pause; onTriggered: {
        const n = t.at++
        try { t.steps[n]() } catch (e) { t.check("step " + n + " ran", false, e); t.finish() }
    } }
    function then(ms) { pause.interval = ms; pause.restart() }
    function finish() { console.warn("update-run: passed=" + t.passed + " failed=" + t.failed); Qt.exit(t.failed ? 1 : 0) }

    Component.onCompleted: {
        const doing = () => t.named("barDoing")
        t.steps = [
            () => { SettingsService.set("barStyle", "drift"); t.then(1200) },
            () => {
                t.check("nothing runs: no plate, and the bar offers the update", !t.named("barRightPlate").visible && t.named("barUpdate").visible)
                t.answer("1.2 0"); NexusState.openAt("updates", t.here); t.then(1200)
            },
            () => {
                t.check("Settings offers it", t.shows("An update is ready") && t.button("Update now") !== null)
                t.shot("1-ready")
                t.button("Update now").press(); t.then(700)
            },
            () => {
                t.check("the password is asked for, and Settings is out of its way", UpdateRunService.run.phase === "asking" && NexusState.open && !nexus.live, UpdateRunService.run.phase + " " + nexus.live)
                t.then(1300)
            },
            () => {
                t.check("once it is given, Settings is back", nexus.live && NexusState.page === "updates")
                t.check("and says that it starts", UpdateRunService.run.phase === "starting" && t.shows("Starting the update"), UpdateRunService.run.phase)
                t.progress({ step: "checking", total: 0, release: "" }); cat.running = true; t.then(900)
            },
            () => {
                t.check("it asked the system's own updater, once, and opened no terminal", t.ran === "busctl --system --timeout=600 call org.rimeos.Rimed1 /org/rimeos/Rimed1 org.rimeos.Rimed1.Updates Apply", t.ran)
                t.check("the page follows the updater", t.shows("Checking for the update"))
                t.check("the plate beside the clock says so", doing().what === "update" && doing().text === "Checking for update", doing().text)
                t.progress({ bytes: 1154000000 }); t.then(1200)
            },
            () => {
                t.check("the plate says how far it is", doing().text === "Downloading 40%" && t.named("barDoingRing").visible, doing().text)
                t.check("and, pointed at, how much and how long", doing().tip.indexOf("Downloading the update (Rime 2027.01.02), 1.2 of 2.8 GB, 14.2 MB/s, about 2 min left") === 0, doing().tip)
                t.check("the bar's icon is not there as well", !t.named("barUpdate").visible)
                t.check("the page says the same", t.shows("Downloading the update") && t.shows("1.2 of 2.8 GB") && t.shows("14.2 MB/s, about 2 min left, 40%"))
                t.check("and has no second update to start", t.button("Update now") === null)
                t.shot("2-downloading")
                t.low = 1; t.looking = true; t.progress({ bytes: 1182300000 }); t.then(500)
            },
            () => {
                t.progress({ bytes: 1210450000 }); t.then(700)
            },
            () => {
                t.looking = false
                t.check("it counts in place", doing().text === "Downloading 43%" && t.low === 1, doing().text + " " + t.low)
                NexusState.close(); t.progress({ bytes: 1211000000 }); t.then(900)
            },
            () => {
                t.shot("3-notch")
                t.check("Settings is closed", !nexus.live)
                doing().activated(); t.progress({ step: "installing", bytes: 2815000000, rate: 0 }); t.then(1200)
            },
            () => {
                t.check("a click on the plate opens the page", nexus.live && NexusState.page === "updates" && NexusState.screenName === t.here)
                t.check("installing: no number where there is none", doing().text === "Installing update" && !t.named("barDoingRing").visible, doing().text)
                t.check("the page shows what is done and what is not", t.shows("Installing the update") && t.shows("2.8 of 2.8 GB") && t.shows("Waiting"))
                t.shot("4-installing")
                t.progress({ state: "done", step: "apps", bytes: 2815000000, partial: true }); t.then(1200)
            },
            () => {
                t.check("done: the plate is gone", !t.named("barRightPlate").visible && !UpdateRunService.active)
                t.check("and what did not go in is said", t.shows("Some apps or device firmware could not be updated."))
                NexusState.close(); t.answer("1 1 Call failed: not authorized for org.rimeos.rimed.apply-update"); t.then(700)
            },

            // From the bar, and nobody gives the password.
            () => { UpdateRunService.start(t.here); t.then(1700) },
            () => {
                t.check("the password window was closed: nothing happens", !NexusState.open && !UpdateRunService.active && UpdateRunService.run.phase === "done", UpdateRunService.run.phase)
                NexusState.openAt("updates", t.here); t.then(300)
            },
            () => { UpdateRunService.start(t.here); t.then(700) },
            () => { t.check("asked from Settings, it steps aside again", !nexus.live && NexusState.open); t.then(900) },
            () => {
                t.check("and is back though nobody gave the password", nexus.live && UpdateRunService.run.phase === "done")
                NexusState.close()
                // The last run's file is there; this one has not written yet.
                t.answer("0 0"); t.then(200)
            },
            () => { UpdateRunService.start(t.here); t.then(1300) },
            () => {
                t.check("started from the bar, Settings opens on it", nexus.live && NexusState.page === "updates")
                t.check("and the last run is not taken for this one", UpdateRunService.run.phase === "starting", UpdateRunService.run.phase)
                t.progress({ step: "checking" }); t.then(600)
            },
            () => { t.progress({ state: "failed", step: "checking", message: "The release server could not be reached." }); t.then(800) },
            () => {
                t.check("a failure says why", t.shows("The update did not go in") && t.shows("The release server could not be reached."))
                t.check("and can be tried again", t.button("Try again") !== null)
                t.check("the bar says so too", t.named("barUpdate").visible && UpdateStateService.indicator.kind === "failed")
                t.shot("5-failed")
                t.progress({ step: "checking" }); t.then(600)
            },
            () => { t.check("an update from a terminal shows as well", UpdateRunService.active && doing().what === "update"); t.then(2800) },
            () => {
                t.check("an updater that went silent is not shown for ever", !UpdateRunService.active && t.shows("The update stopped before it was finished."), UpdateRunService.run.phase)
                NexusState.close()
                t.answer("0 1 Call failed: Apply installs updates on Rime on NixOS only (rime-update.service); on this system run `sudo rime update`"); t.then(300)
            },
            () => { UpdateRunService.start(t.here); t.then(800) },
            () => { cat.running = true; t.then(300) },
            () => {
                t.check("a system with no such updater gets its terminal", (t.ran.match(/^terminal /mg) || []).length === 1 && t.ran.endsWith("sudo rime update") && !NexusState.open, t.ran)
                t.finish()
            }
        ]
        t.then(1500)
    }
}
