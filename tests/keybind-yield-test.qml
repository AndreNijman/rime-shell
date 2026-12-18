import Quickshell
import Quickshell.Io
import QtQuick
import "./src/services"
import "./src/services/config_tab"
import "./src"

// A new default must never land on a combination the user already uses.
// Run by tests/run-keybind-yield-test.sh, which writes a keybinds.json that
//   - binds dashboard-launcher to "ALT + SUPER" + "A": quick-toggle's default
//     (SUPER + ALT + A), spelled in the other modifier order;
//   - binds clipboard-toggle and wallpaper-toggle both to SUPER + ALT + Z,
//     the duplicate a hand-edited file (or a half-applied swap) can hold.
// Checked through the shipped KeybindService and Settings → Keybinds page:
//   - quick-toggle, never set by the user, gives way: unbound, no shortcut;
//     the launcher keeps the combination the user gave it;
//   - the generated KDL and Lua carry each combination once;
//   - saving does not write the yielded default out as an unbind;
//   - the Keybinds page shows quick-toggle as Unbound.
// The runner then gives the KDL this writes to `niri validate`.
ShellRoot {
    id: root

    property int passed: 0
    property int failed: 0
    function check(name, cond, detail) {
        if (cond) { root.passed++; console.log("  PASS  " + name) }
        else      { root.failed++; console.log("  FAIL  " + name + (detail !== undefined ? " (" + detail + ")" : "")) }
    }

    function count(text, needle) {
        let n = 0, at = text.indexOf(needle)
        while (at >= 0) { n++; at = text.indexOf(needle, at + needle.length) }
        return n
    }

    function findRow(item, action) {
        if (!item) return null
        if (item.action === action && item._pillText !== undefined) return item
        const kids = item.children || []
        for (let i = 0; i < kids.length; i++) {
            const r = root.findRow(kids[i], action)
            if (r) return r
        }
        if (item.contentItem && item.contentItem !== item) return root.findRow(item.contentItem, action)
        return null
    }

    FloatingWindow {
        id: win
        implicitWidth: 900; implicitHeight: 4000
        visible: true
        color: "#101012"
        KeybindsPage { id: page; anchors.fill: parent }
    }

    Timer {
        interval: 250; repeat: true; running: true
        property int tries: 0
        onTriggered: {
            tries++
            if (Object.keys(KeybindService.keybinds || {}).length > 0) { running = false; settle.start() }
            else if (tries > 40) {
                running = false
                console.log("  FAIL  KeybindService never loaded its model")
                console.log("passed=" + root.passed + " failed=" + (root.failed + 1))
                Qt.exit(1)
            }
        }
    }
    Timer { id: settle; interval: 700; onTriggered: root.run() }

    function run() {
        const kb = KeybindService.keybinds
        check("the launcher keeps the combination the user gave it",
              KeybindService._combo(kb["dashboard-launcher"].mods, kb["dashboard-launcher"].key)
              === KeybindService._combo("SUPER + ALT", "A"),
              kb["dashboard-launcher"].mods + " + " + kb["dashboard-launcher"].key)
        check("quick-toggle's default (SUPER + ALT + A) gives way: unbound",
              kb["quick-toggle"].key === "", JSON.stringify(kb["quick-toggle"]))
        check("…named as yielded to the launcher",
              KeybindService.isYielded("quick-toggle") && KeybindService._yielded["quick-toggle"] === "dashboard-launcher")
        check("…and it has no shortcut to show (sheet, More menu, tooltips)",
              KeybindService.shortcutText("quick-toggle") === "")
        check("a default nobody took keeps its combination (cheatsheet-toggle on SUPER + SLASH)",
              KeybindService.shortcutText("cheatsheet-toggle") === "SUPER + SLASH")
        check("modifier order and case do not make a different combination",
              KeybindService._combo("ALT + super", "a") === KeybindService._combo("SUPER + ALT", "A")
              && KeybindService._combo("CONTROL+SHIFT", "x") === KeybindService._combo("SHIFT + CTRL", "X"))

        // Bind lines, each combination folded to one spelling: niri reads
        // "Alt+Mod+A" and "Mod+Alt+A" as the same bind.
        const kdl = KeybindService._genKdl()
        const kdlCombos = kdl.split("\n").filter(l => /^    [A-Za-z0-9_+]+ [{ ]/.test(l))
            .map(l => { const t = l.trim().split(" ")[0].toUpperCase().split("+"); const k = t.pop(); return t.sort().join("+") + "+" + k })
        const kdlCount = c => kdlCombos.filter(x => x === c).length
        check("the KDL binds Mod+Alt+A once", kdlCount("ALT+MOD+A") === 1, kdlCount("ALT+MOD+A") + " times")
        check("the KDL binds Mod+Alt+Z once though two actions the user set hold it",
              kdlCount("ALT+MOD+Z") === 1, kdlCount("ALT+MOD+Z") + " times")
        const dupes = kdlCombos.filter((c, i) => kdlCombos.indexOf(c) !== i)
        check("no combination appears twice anywhere in the KDL", dupes.length === 0, dupes.join(", "))

        const lua = KeybindService._genLua()
        const luaBinds = lua.split("\n").filter(l => l.indexOf("hl.bind(") === 0).map(l => (/hl\.bind\("([^"]+)"/.exec(l) || [])[1])
        const luaA = luaBinds.filter(c => c && KeybindService._combo(c.split("+").slice(0, -1).join("+"), c.split("+").pop().trim())
                                          === KeybindService._combo("SUPER + ALT", "A"))
        check("the Hyprland Lua binds SUPER + ALT + A once", luaA.length === 1, luaA.length + " times")

        const row = root.findRow(page, "quick-toggle")
        check("Settings → Keybinds has a row for quick-toggle", row !== null)
        check("…showing it Unbound", row !== null && row._pillText === "Unbound",
              row ? row._pillText : "no row")

        KeybindService.save()
        saved.start()
    }

    Timer {
        id: saved; interval: 1200
        onTriggered: {
            jsonFile.reload()
            let json = {}
            try { json = JSON.parse(jsonFile.text() || "{}") } catch (e) {}
            check("saving does not write the yielded default out as an unbind",
                  json["quick-toggle"] === undefined, JSON.stringify(json))
            check("…and keeps the user's own bindings",
                  json["dashboard-launcher"] !== undefined && json["clipboard-toggle"] !== undefined)
            console.log("passed=" + root.passed + " failed=" + root.failed)
            Qt.exit(root.failed === 0 ? 0 : 1)
        }
    }
    FileView {
        id: jsonFile
        path: KeybindService._jsonPath
        blockLoading: true
        watchChanges: true
    }
}
