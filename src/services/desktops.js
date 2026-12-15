// ─── desktops.js ─────────────────────────────────────────────────────────────
// Config → Desktops, away from QML so node can test it (tests/desktops-test.js).
//
// The input is /etc/rime/catalogue.json, the catalogue the running system was
// built with: `features` (each with `group`, `in_system`, `switch`, `title`,
// `summary`, `offered`) and `floors` (published variant → {disk_gb,
// store_bytes}, rime-os nix/release/floors.nix).
//
// Any number of desktops can be installed together (rime-os
// docs/nixos/desktops.md D3), so the system an action selects is every feature
// this system carries, desktops included, plus the desktop being installed or
// minus the one being removed. Its name is "plain", then those features sorted
// and joined by "-", as the release names its variants
// (nix/release/variants.nix). A combination the catalogue has no floor for gets
// no figure, never a neighbour's.
"use strict";

// The ids to look for when a catalogue predates the `group` field.
var KNOWN_IDS = ["gnome", "kde", "cosmic"]

function isDesktop(id, f) {
    return !!f && (f.group === "desktop" || (f.group === undefined && KNOWN_IDS.indexOf(id) >= 0))
}

// [{id, title, summary, inSystem, switchPath}]: Rime's order first (GNOME,
// KDE Plasma, COSMIC), then any other by id.
function desktops(cat) {
    if (!cat || !cat.features)
        return []
    var rank = function (id) { var i = KNOWN_IDS.indexOf(id); return i < 0 ? 99 : i }
    var ids = Object.keys(cat.features).sort(function (a, b) {
        return rank(a) - rank(b) || (a < b ? -1 : a > b ? 1 : 0)
    })
    var out = []
    for (var i = 0; i < ids.length; i++) {
        var id = ids[i], f = cat.features[id]
        if (!isDesktop(id, f) || f.offered === false)
            continue
        out.push({ id: id, title: f.title || id, summary: f.summary || "",
                   inSystem: f.in_system === true, switchPath: f.switch || "" })
    }
    return out
}

// The variant name for a set of feature ids.
function variantName(features) {
    var names = features.slice().sort()
    return ["plain"].concat(names).join("-")
}

// The features this system carries (desktops included).
function inSystem(cat) {
    var fs = (cat && cat.features) || {}
    return Object.keys(fs).filter(function (k) { return fs[k] && fs[k].in_system === true })
}

// The variant `rime install <id>` ("install") or `rime remove <id>` ("remove")
// selects. Any other verb: the variant this system is.
function variantAfter(cat, verb, id) {
    var now = inSystem(cat)
    if (verb !== "install" && verb !== "remove")
        return variantName(now)
    var rest = now.filter(function (k) { return k !== id })
    return variantName(verb === "install" ? rest.concat([id]) : rest)
}

function floorOf(cat, variant) {
    return cat && cat.floors ? cat.floors[variant] || null : null
}

// "Needs a disk of at least N GB": the floor of the system installing `id`
// selects. Empty when the catalogue publishes no floor for that combination.
function floorText(cat, id) {
    var fl = floorOf(cat, variantAfter(cat, "install", id))
    return fl && fl.disk_gb ? "Needs a disk of at least " + fl.disk_gb + " GB" : ""
}

// What a desktop costs on disk: the difference between the floor store sizes of
// the system with it and the system without it, everything else as it is now.
// Not installed: "Adds about X GB on disk". Installed: "Takes about X GB on
// disk" (removing it does not return the space at once: the old system stays
// until Rime prunes it). Empty when either floor is missing. A sentence of its
// own: the page joins the row's sentences with ". ".
function sizeText(cat, id) {
    var installed = inSystem(cat).indexOf(id) >= 0
    var withIt = floorOf(cat, variantAfter(cat, "install", id))
    var without = floorOf(cat, variantAfter(cat, "remove", id))
    if (!withIt || !without || !withIt.store_bytes || !without.store_bytes)
        return ""
    var bytes = withIt.store_bytes - without.store_bytes
    if (bytes <= 0)
        return ""
    return (installed ? "Takes about " : "Adds about ") + (bytes / 1e9).toFixed(1) + " GB on disk"
}

// What `rime install <id>` or `rime remove <id>` reported, read from all it
// printed (stdout and stderr together) and its exit code: {status, line,
// failed}. `status` is the row's short state, `line` the CLI's own sentence for
// it (without "rime: "). The sentence is found by what it says, from the last
// line up, never taken as simply the last line: `remove` ends with "your files
// ... are kept" on older CLIs. Both the older and the current wording of each
// outcome are read. Every line the current CLI ends with is in
// tests/fixtures/desktops/outcomes.tsv, a copy of rime-os
// rimed/rime/tests/fixtures/desktop-outcomes.tsv that rime-os checks against
// what `rime` prints. A line none of these rules knows (a newer CLI's wording)
// shows "Restart to finish": true of every change the CLI exits 0 for, and
// never "Installed" for a removal that waits for the restart.
var OUTCOMES = [
    // The machine runs an older release than the newest it has installed (a
    // newer one waits for the restart, or it was rolled back): rime changes no
    // desktop there and says how to move forward.
    [/older than the newest release it has installed/, "Needs the newest release"],
    // A newer release waits for the restart: its own `rime` decides (install,
    // remove), or the old CLI's "restart into it, then `sudo rime update`".
    [/decides this, not the one running now|restart into it/, "Restart first"],
    [/ is switched off/, "Switched off"],
    [/ is not installed:/, "Not installed"],
    [/ is installed for the next restart/, "Installs at the next restart"],
    [/ is installed\./, "Installed"],
    [/ is removed (at|from) the next restart/, "Removes at the next restart"],
    [/ is removed\./, "Removed"],
    // The release has no system with this desktop yet: selected, installed by a later update.
    [/^(rime: )?selected for this machine/, "Selected"],
]

function outcome(text, code) {
    var lines = String(text || "").split("\n").map(function (l) { return l.trim() })
                                  .filter(function (l) { return l !== "" })
    var strip = function (l) { return l.replace(/^rime: /, "") }
    if (code === 126 || code === 127)
        return { status: "", line: "Not authorized.", failed: true }
    // A refusal exits 1 and changes nothing; the first two rules are the
    // refusals that are not failures (they say how to go on).
    var rules = code === 0 ? OUTCOMES.length : 2
    for (var i = lines.length - 1; i >= 0; i--)
        for (var j = 0; j < rules; j++)
            if (OUTCOMES[j][0].test(lines[i]))
                return { status: OUTCOMES[j][1], line: strip(lines[i]), failed: false }
    if (code !== 0)
        return { status: "Failed", line: lines.length ? strip(lines[lines.length - 1]) : "Failed (" + code + ").",
                 failed: true }
    return { status: "Restart to finish", line: lines.length ? strip(lines[lines.length - 1]) : "Done.", failed: false }
}

if (typeof module !== "undefined" && module.exports)
    module.exports = { KNOWN_IDS: KNOWN_IDS, isDesktop: isDesktop, desktops: desktops, variantName: variantName,
                       inSystem: inSystem, variantAfter: variantAfter, floorText: floorText, sizeText: sizeText,
                       outcome: outcome }
