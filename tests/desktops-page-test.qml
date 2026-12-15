import Quickshell
import Quickshell.Io
import QtQuick
import "./src"
import "./src/theme"
import "./src/services"
import "./src/nexus"

// ─────────────────────────────────────────────────────────────────────────────
// Config → Desktops, BUILT AND DRAWN, with GNOME installed. Run via
// tests/run-desktops-page-test.sh.
//
// The page is built through PageRegistry, the way Nexus builds it, and reads
// tests/fixtures/desktops/catalogue.json through RIME_CATALOGUE. `pkexec` is a
// stub first on PATH that records its argv and prints what `rime install kde`
// prints while another desktop's session is open (to stdout the update steps,
// to stderr the desktop's own lines, the result last).
//
// What it proves: KDE Plasma can be installed beside GNOME (no refusal, the
// button works and runs `pkexec /usr/bin/rime install kde`); the figures are
// those of the system with both; a combination the catalogue has no floor for
// shows no figure; and the page shows the CLI's result line, which says the
// install waits for the restart.
// ─────────────────────────────────────────────────────────────────────────────
ShellRoot {
    id: root

    readonly property string argvLog: Quickshell.env("RIME_DT_ARGV") || ""

    property int passed: 0
    property int failed: 0

    function check(name, cond, detail) {
        if (cond) { root.passed++; console.log("  PASS  " + name) }
        else { root.failed++; console.log("  FAIL  " + name + (detail ? "  [" + detail + "]" : "")) }
    }
    function eq(name, got, want) { root.check(name, got === want, "got '" + got + "', want '" + want + "'") }

    function collect(obj, has, out) {
        if (!obj) return out
        if (obj[has] !== undefined) out.push(obj)
        const kids = obj.children
        if (kids)
            for (let i = 0; i < kids.length; i++) root.collect(kids[i], has, out)
        return out
    }
    function row(label) {
        const r = root.collect(root.page, "disabledReason", []).filter(x => x.label === label)
        return r.length === 1 ? r[0] : null
    }
    function buttonIn(r) {
        const b = r ? root.collect(r, "variant", []).filter(x => x.clicked !== undefined && x.label !== undefined) : []
        return b.length === 1 ? b[0] : null
    }
    function showing(needle) {
        const ts = root.collect(root.page, "truncated", [])
        for (let i = 0; i < ts.length; i++)
            if (ts[i].visible && String(ts[i].text).indexOf(needle) >= 0) return ts[i]
        return null
    }

    property var _cond: null
    property var _then: null
    property string _waitName: ""
    property int _ticks: 0
    function waitFor(name, cond, then) {
        root._waitName = name; root._cond = cond; root._then = then; root._ticks = 0
        waiter.restart()
    }
    Timer {
        id: waiter
        interval: 100
        repeat: true
        onTriggered: {
            if (root._cond()) { stop(); const t = root._then; root._then = null; t(); return }
            if (++root._ticks >= 150) {
                stop()
                root.check("waited for: " + root._waitName, false)
                const t = root._then; root._then = null; t()
            }
        }
    }

    FileView { id: argv; path: root.argvLog; printErrors: false; blockLoading: true }

    function finish() {
        console.log("")
        console.log("passed=" + root.passed + " failed=" + root.failed)
        Qt.exit(root.failed === 0 ? 0 : 1)
    }

    FloatingWindow {
        id: stage
        width: 980
        height: 900
        visible: true
        color: "#101012"
        Loader {
            id: pageLoader
            anchors.fill: parent
            sourceComponent: {
                const p = PageRegistry.pageFor("desktops")
                return p ? p.component : null
            }
        }
    }
    readonly property var page: pageLoader.item

    Component.onCompleted: root.waitFor("the catalogue is read", () => root.row("KDE Plasma") !== null, function () {
        const gnome = root.row("GNOME"), kde = root.row("KDE Plasma"), cosmic = root.row("COSMIC")
        root.check("three desktops are listed, and not Gaming", gnome && kde && cosmic && root.row("Gaming") === null)
        root.eq("GNOME is installed", gnome ? gnome.status : "", "Installed")
        root.eq("GNOME offers Remove", root.buttonIn(gnome) ? root.buttonIn(gnome).label : "", "Remove")
        root.eq("GNOME's description is in sentences", gnome ? gnome.description : "",
                "The GNOME desktop. Takes about 1.1 GB on disk")

        // The refusal that was here: "GNOME is installed: remove it first".
        root.eq("KDE Plasma is not refused beside GNOME", kde ? kde.disabledReason : "(no row)", "")
        root.check("KDE Plasma's figures are those of the system with both",
                   kde && kde.description.indexOf("Adds about 2.4 GB on disk") >= 0
                       && kde.description.indexOf("Needs a disk of at least 20 GB") >= 0, kde ? kde.description : "")
        root.check("COSMIC beside GNOME has no published floor, so no figure",
                   cosmic && cosmic.description.indexOf("GB") < 0 && cosmic.disabledReason === "",
                   cosmic ? cosmic.description : "")
        root.check("the page says desktops go beside each other",
                   root.showing("you can install any of these beside each other") !== null)
        root.check("the page no longer says one at a time", root.showing("one other desktop at a time") === null)
        root.check("the page no longer promises a change without a restart", root.showing("nothing restarts") === null)
        root.check("the page says a change usually takes effect at the next restart",
                   root.showing("usually takes effect at the next restart") !== null)

        const install = root.buttonIn(kde)
        root.check("KDE Plasma's Install button is enabled", install && install.label === "Install" && install.enabled)
        if (!install) { root.finish(); return }
        install.clicked()
        root.waitFor("the CLI's result line", () => root.showing("is installed for the next restart") !== null, function () {
            root.check("the result is the CLI's own last line",
                       root.showing("rime: KDE Plasma is installed for the next restart. Restart, then choose KDE Plasma at the login screen.") !== null)
            argv.reload()
            root.eq("it ran pkexec /usr/bin/rime install kde", String(argv.text()).trim(), "/usr/bin/rime install kde")
            root.finish()
        })
    })
}
